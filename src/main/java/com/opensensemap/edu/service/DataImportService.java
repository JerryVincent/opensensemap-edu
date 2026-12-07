package com.opensensemap.edu.service;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.boot.context.event.ApplicationReadyEvent;
import org.springframework.context.event.EventListener;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Service;

import javax.sql.DataSource;
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.sql.Connection;
import java.sql.PreparedStatement;
import java.sql.ResultSet;
import java.sql.SQLException;
import java.sql.Statement;
import java.sql.Timestamp;
import java.time.Duration;
import java.time.Instant;
import java.time.OffsetDateTime;
import java.time.ZoneOffset;
import java.time.format.DateTimeFormatter;
import java.util.*;
import java.util.concurrent.atomic.AtomicBoolean;

/**
 * DataImportService - Fetches device, sensor and measurement data from the
 * openSenseMap API and populates the database.
 *
 * <ul>
 *   <li><b>Initial import:</b> runs on startup if the device table is empty.</li>
 *   <li><b>Scheduled refresh:</b> runs daily (configurable) to delete old
 *       measurements and fetch fresh ones. Devices and sensors are upserted.</li>
 * </ul>
 *
 * The schedule can be configured via the {@code opensensemap.import.cron}
 * property (default: every day at 03:00 UTC).
 */
@Service
public class DataImportService {

    private static final Logger logger = LoggerFactory.getLogger(DataImportService.class);

    @Value("${opensensemap.api.url:https://api.opensensemap.org}")
    private String apiBaseUrl;

    @Value("${opensensemap.import.enabled:true}")
    private boolean importEnabled;

    private final DataSource dataSource;
    private final ObjectMapper objectMapper = new ObjectMapper();

    /** Guard against overlapping runs (startup + scheduled firing at the same time). */
    private final AtomicBoolean running = new AtomicBoolean(false);

    // Bounding boxes for German cities (lat_min, lat_max, lon_min, lon_max)
    private static final double[][] BOUNDING_BOXES = {
        // Münster (main focus)
        {51.85, 52.05, 7.50, 7.75},
        // Berlin
        {52.40, 52.60, 13.20, 13.55},
        // Hamburg
        {53.45, 53.65, 9.85, 10.15},
        // München
        {48.05, 48.25, 11.45, 11.70},
        // Köln / Bonn
        {50.85, 51.00, 6.85, 7.10},
        // Stuttgart
        {48.70, 48.85, 9.10, 9.25},
    };

    // Max devices per region (keep total manageable for free tier)
    private static final int MAX_DEVICES_PER_REGION = 50;
    // Max measurements per sensor
    private static final int MAX_MEASUREMENTS_PER_SENSOR = 100;
    // Total measurement cap
    private static final int MAX_TOTAL_MEASUREMENTS = 200_000;

    private final HttpClient httpClient;

    public DataImportService(DataSource dataSource) {
        this.dataSource = dataSource;
        this.httpClient = HttpClient.newBuilder()
                .connectTimeout(Duration.ofSeconds(15))
                .build();
    }

    // ── Startup ──────────────────────────────────────────────────────────

    /**
     * Runs in a background thread after the web server is ready,
     * so the HTTP port is open and Render's health check passes.
     * Only imports if the device table is empty (fresh database).
     */
    @EventListener(ApplicationReadyEvent.class)
    public void onApplicationReady() {
        if (!importEnabled) {
            logger.info("Data import is disabled (opensensemap.import.enabled=false)");
            return;
        }
        Thread importThread = new Thread(() -> {
            try {
                if (isDeviceTableEmpty()) {
                    logger.info("Device table is empty - running initial import");
                    doImport(true);
                } else {
                    logger.info("Device table already has data - skipping initial import");
                }
            } catch (Exception e) {
                logger.error("Startup import check failed: {}", e.getMessage(), e);
            }
        }, "data-import");
        importThread.setDaemon(true);
        importThread.start();
    }

    // ── Scheduled refresh ────────────────────────────────────────────────

    /**
     * Scheduled data refresh. Deletes old measurements and fetches fresh
     * ones. Devices and sensors are upserted (inserted or updated).
     *
     * Default schedule: every day at 03:00 UTC.
     * Override with {@code opensensemap.import.cron} property.
     */
    @Scheduled(cron = "${opensensemap.import.cron:0 0 3 * * *}")
    public void scheduledRefresh() {
        if (!importEnabled) return;
        logger.info("=== Scheduled data refresh triggered ===");
        doImport(false);
    }

    // ── Core import logic ────────────────────────────────────────────────

    /**
     * @param initialImport true for first-time import (no data exists yet),
     *                      false for a refresh (delete old measurements first).
     */
    private void doImport(boolean initialImport) {
        if (!running.compareAndSet(false, true)) {
            logger.info("Import already in progress - skipping");
            return;
        }

        try {
            logger.info("=== Starting openSenseMap data {} ===",
                    initialImport ? "import" : "refresh");
            long startTime = System.currentTimeMillis();

            if (!initialImport) {
                deleteOldMeasurements();
            }

            int totalDevices = 0;
            int totalSensors = 0;
            int totalMeasurements = 0;

            for (double[] bbox : BOUNDING_BOXES) {
                String regionName = String.format(Locale.US, "lat[%.2f-%.2f] lon[%.2f-%.2f]",
                        bbox[0], bbox[1], bbox[2], bbox[3]);
                logger.info("Fetching boxes for region: {}", regionName);

                try {
                    List<JsonNode> boxes = fetchBoxes(bbox);
                    logger.info("  Found {} boxes in {}", boxes.size(), regionName);

                    int regionDevices = 0;
                    for (JsonNode box : boxes) {
                        if (regionDevices >= MAX_DEVICES_PER_REGION) break;
                        if (totalMeasurements >= MAX_TOTAL_MEASUREMENTS) {
                            logger.info("  Reached measurement cap ({}) - stopping",
                                    MAX_TOTAL_MEASUREMENTS);
                            break;
                        }

                        try {
                            int[] counts = importBox(box, !initialImport);
                            totalDevices++;
                            totalSensors += counts[0];
                            totalMeasurements += counts[1];
                            regionDevices++;
                            if (regionDevices % 10 == 0) {
                                logger.info("  Imported {} devices so far in this region",
                                        regionDevices);
                            }
                        } catch (Exception e) {
                            logger.warn("  Skipping box {} ({}): {}",
                                    box.path("_id").asText(),
                                    box.path("name").asText("?"),
                                    e.getMessage());
                        }
                    }
                } catch (Exception e) {
                    logger.warn("Failed to fetch boxes for {}: {}", regionName, e.getMessage());
                }

                if (totalMeasurements >= MAX_TOTAL_MEASUREMENTS) break;
            }

            long elapsed = (System.currentTimeMillis() - startTime) / 1000;
            logger.info("=== {} complete: {} devices, {} sensors, {} measurements in {}s ===",
                    initialImport ? "Import" : "Refresh",
                    totalDevices, totalSensors, totalMeasurements, elapsed);

        } catch (Exception e) {
            logger.error("Data import failed: {}", e.getMessage(), e);
        } finally {
            running.set(false);
        }
    }

    // ── Cleanup ──────────────────────────────────────────────────────────

    /**
     * Deletes all measurements so the refresh starts clean.
     * Devices and sensors are kept and upserted during import.
     */
    private void deleteOldMeasurements() {
        logger.info("Deleting old measurements...");
        try (Connection conn = dataSource.getConnection();
             Statement stmt = conn.createStatement()) {
            int deleted = stmt.executeUpdate("DELETE FROM measurement");
            logger.info("Deleted {} measurements", deleted);
        } catch (SQLException e) {
            logger.error("Failed to delete measurements: {}", e.getMessage(), e);
        }
    }

    // ── Helpers ───────────────────────────────────────────────────────────

    private boolean isDeviceTableEmpty() {
        try (Connection conn = dataSource.getConnection();
             Statement stmt = conn.createStatement();
             ResultSet rs = stmt.executeQuery("SELECT COUNT(*) FROM device")) {
            rs.next();
            return rs.getInt(1) == 0;
        } catch (SQLException e) {
            logger.warn("Could not check device table: {}", e.getMessage());
            return false; // Don't import if we can't check
        }
    }

    /**
     * Fetch boxes from openSenseMap API within a bounding box.
     */
    private List<JsonNode> fetchBoxes(double[] bbox) throws Exception {
        String url = String.format(Locale.US,
                "%s/boxes?bbox=%.4f,%.4f,%.4f,%.4f&format=json",
                apiBaseUrl, bbox[2], bbox[0], bbox[3], bbox[1]);

        logger.info("  Requesting: {}", url);

        HttpRequest request = HttpRequest.newBuilder()
                .uri(URI.create(url))
                .timeout(Duration.ofSeconds(60))
                .GET()
                .build();

        HttpResponse<String> response = httpClient.send(request,
                HttpResponse.BodyHandlers.ofString());

        logger.info("  API response: status={}, body length={} chars",
                response.statusCode(), response.body().length());

        if (response.statusCode() != 200) {
            throw new RuntimeException("API returned " + response.statusCode());
        }

        JsonNode root = objectMapper.readTree(response.body());
        List<JsonNode> boxes = new ArrayList<>();
        if (root.isArray()) {
            root.forEach(boxes::add);
        }
        return boxes;
    }

    /**
     * Import a single box (device + sensors + measurements).
     *
     * @param upsert true to update existing devices/sensors on conflict
     */
    private int[] importBox(JsonNode box, boolean upsert) throws Exception {
        String boxId = box.path("_id").asText();
        String name = box.path("name").asText("Unknown");

        // Extract coordinates [longitude, latitude]
        JsonNode coords = box.path("currentLocation").path("coordinates");
        double longitude = coords.path(0).asDouble(0);
        double latitude = coords.path(1).asDouble(0);

        // Extract other fields
        String description = box.path("description").asText(null);
        String image = box.path("image").asText(null);
        String website = box.path("weblink").asText(null);
        String exposure = box.path("exposure").asText("unknown").toLowerCase();
        String model = box.path("model").asText(null);
        String modelValue = mapModel(model);

        // Parse dates
        Timestamp createdAt = parseTimestamp(box.path("createdAt").asText(null));
        Timestamp updatedAt = parseTimestamp(box.path("updatedAt").asText(null));
        if (createdAt == null) createdAt = Timestamp.from(Instant.now());
        if (updatedAt == null) updatedAt = createdAt;

        // Tags — the API field is "grouptag"
        List<String> tags = new ArrayList<>();
        box.path("grouptag").forEach(t -> tags.add(t.asText()));
        if (tags.isEmpty()) {
            box.path("tag").forEach(t -> tags.add(t.asText()));
        }

        // Insert (or upsert) device
        try (Connection conn = dataSource.getConnection()) {
            String insertDevice = upsert
                ? """
                    INSERT INTO device (id, name, image, website, description, tags,
                        exposure, status, model, "public", created_at, updated_at,
                        latitude, longitude, user_id)
                    VALUES (?, ?, ?, ?, ?, ?, ?::text, 'active'::text, ?, true, ?, ?, ?, ?, ?)
                    ON CONFLICT (id) DO UPDATE SET
                        name = EXCLUDED.name,
                        image = EXCLUDED.image,
                        description = EXCLUDED.description,
                        tags = EXCLUDED.tags,
                        exposure = EXCLUDED.exposure,
                        model = EXCLUDED.model,
                        updated_at = EXCLUDED.updated_at,
                        latitude = EXCLUDED.latitude,
                        longitude = EXCLUDED.longitude
                    """
                : """
                    INSERT INTO device (id, name, image, website, description, tags,
                        exposure, status, model, "public", created_at, updated_at,
                        latitude, longitude, user_id)
                    VALUES (?, ?, ?, ?, ?, ?, ?::text, 'active'::text, ?, true, ?, ?, ?, ?, ?)
                    ON CONFLICT (id) DO NOTHING
                    """;

            try (PreparedStatement ps = conn.prepareStatement(insertDevice)) {
                ps.setString(1, boxId);
                ps.setString(2, name);
                ps.setString(3, image);
                ps.setString(4, website);
                ps.setString(5, description);
                ps.setArray(6, conn.createArrayOf("text", tags.toArray(new String[0])));
                ps.setString(7, exposure);
                ps.setString(8, modelValue);
                ps.setTimestamp(9, createdAt);
                ps.setTimestamp(10, updatedAt);
                ps.setDouble(11, latitude);
                ps.setDouble(12, longitude);
                ps.setString(13, "opensensemap-import");
                ps.executeUpdate();
            }

            // Import sensors
            JsonNode sensors = box.path("sensors");
            int sensorCount = 0;
            int measurementCount = 0;

            if (sensors.isArray()) {
                for (JsonNode sensor : sensors) {
                    String sensorId = sensor.path("_id").asText();
                    String title = sensor.path("title").asText("Unknown");
                    String unit = sensor.path("unit").asText(null);
                    String sensorType = sensor.path("sensorType").asText(null);
                    String icon = sensor.path("icon").asText(null);

                    JsonNode lastMeasurement = sensor.path("lastMeasurement");
                    String lastMeasurementJson = lastMeasurement.isMissingNode()
                            || lastMeasurement.isNull()
                            ? null : objectMapper.writeValueAsString(lastMeasurement);

                    String insertSensor = upsert
                        ? """
                            INSERT INTO sensor (id, title, unit, sensor_type, icon, status,
                                created_at, updated_at, device_id, "lastMeasurement")
                            VALUES (?, ?, ?, ?, ?, 'active'::text, ?, ?, ?, ?::jsonb)
                            ON CONFLICT (id) DO UPDATE SET
                                title = EXCLUDED.title,
                                unit = EXCLUDED.unit,
                                sensor_type = EXCLUDED.sensor_type,
                                icon = EXCLUDED.icon,
                                updated_at = EXCLUDED.updated_at,
                                "lastMeasurement" = EXCLUDED."lastMeasurement"
                            """
                        : """
                            INSERT INTO sensor (id, title, unit, sensor_type, icon, status,
                                created_at, updated_at, device_id, "lastMeasurement")
                            VALUES (?, ?, ?, ?, ?, 'active'::text, ?, ?, ?, ?::jsonb)
                            ON CONFLICT (id) DO NOTHING
                            """;

                    try (PreparedStatement ps = conn.prepareStatement(insertSensor)) {
                        ps.setString(1, sensorId);
                        ps.setString(2, title);
                        ps.setString(3, unit);
                        ps.setString(4, sensorType);
                        ps.setString(5, icon);
                        ps.setTimestamp(6, createdAt);
                        ps.setTimestamp(7, updatedAt);
                        ps.setString(8, boxId);
                        ps.setString(9, lastMeasurementJson);
                        ps.executeUpdate();
                    }
                    sensorCount++;

                    // Fetch measurements for this sensor
                    try {
                        int mCount = importMeasurements(conn, boxId, sensorId);
                        measurementCount += mCount;
                    } catch (Exception e) {
                        logger.warn("    No measurements for sensor {}: {}",
                                sensorId, e.getMessage());
                    }
                }
            }

            return new int[]{sensorCount, measurementCount};
        }
    }

    /**
     * Fetch and import measurements for a sensor (last 7 days).
     */
    private int importMeasurements(Connection conn, String boxId,
                                   String sensorId) throws Exception {
        String url = String.format("%s/boxes/%s/data/%s?from-date=%s&to-date=%s",
                apiBaseUrl,
                boxId,
                sensorId,
                OffsetDateTime.now(ZoneOffset.UTC).minusDays(7)
                        .format(DateTimeFormatter.ISO_OFFSET_DATE_TIME),
                OffsetDateTime.now(ZoneOffset.UTC)
                        .format(DateTimeFormatter.ISO_OFFSET_DATE_TIME));

        HttpRequest request = HttpRequest.newBuilder()
                .uri(URI.create(url))
                .timeout(Duration.ofSeconds(15))
                .GET()
                .build();

        HttpResponse<String> response = httpClient.send(request,
                HttpResponse.BodyHandlers.ofString());

        if (response.statusCode() != 200) {
            return 0;
        }

        JsonNode measurements = objectMapper.readTree(response.body());
        if (!measurements.isArray()) return 0;

        int count = 0;
        String insertMeasurement = """
            INSERT INTO measurement (sensor_id, time, value)
            VALUES (?, ?::timestamptz, ?)
            ON CONFLICT (sensor_id, time) DO NOTHING
            """;

        try (PreparedStatement ps = conn.prepareStatement(insertMeasurement)) {
            for (JsonNode m : measurements) {
                if (count >= MAX_MEASUREMENTS_PER_SENSOR) break;

                String timeStr = m.path("createdAt").asText(null);
                if (timeStr == null) continue;
                double value = m.path("value").asDouble(Double.NaN);
                if (Double.isNaN(value)) {
                    String valStr = m.path("value").asText(null);
                    if (valStr != null) {
                        try { value = Double.parseDouble(valStr); }
                        catch (NumberFormatException e) { continue; }
                    } else {
                        continue;
                    }
                }

                ps.setString(1, sensorId);
                ps.setString(2, timeStr);
                ps.setDouble(3, value);
                ps.addBatch();
                count++;

                if (count % 500 == 0) {
                    ps.executeBatch();
                }
            }
            if (count > 0) {
                ps.executeBatch();
            }
        }

        return count;
    }

    private String mapModel(String model) {
        if (model == null) return "custom";
        return model;
    }

    private Timestamp parseTimestamp(String isoDate) {
        if (isoDate == null || isoDate.isEmpty()) return null;
        try {
            Instant instant = Instant.parse(isoDate);
            return Timestamp.from(instant);
        } catch (Exception e) {
            return null;
        }
    }
}
