-- =====================================================================
-- openSenseMap Edu - Fixes for the original scenario tasks
-- =====================================================================
-- Tasks are matched by scenario title + task title, so the script works
-- even if task ids differ between databases. Safe to run more than once.
--
-- Air Quality Detective
--   * "Find Temperature Sensors" / "Connect Sensors to Stations":
--     the Expected Result text talked about PM10 sensors.
--   * "Check Recent Temperatures": the hint told students to add LIMIT 100,
--     but the sample solution has no LIMIT, so following the hint gave a
--     "row count mismatch". The query also returned every temperature
--     reading of the day (~480k rows locally, ~2M in production), which is
--     close to the 10 s timeout. It now looks for suspiciously hot readings
--     (> 30 °C) of 'Temperatur' sensors: a few thousand rows, < 1 s.
--   * "Temperature Sensors per Device": "top 10" with LIMIT breaks when the
--     10th and 11th device have the same count (the validator may then pick
--     a different device than the student). It now uses HAVING >= 10, which
--     always gives the same rows, and fits the scenario's HAVING objective.
--
-- Run with:
--   psql -h localhost -U edu_admin -d opensensemap_edu -f sql/fix_existing_tasks.sql
-- =====================================================================

BEGIN;

UPDATE task t
SET expected_result_description = 'A list of all sensors with "Temperatur" in their title, showing their id and title.'
FROM scenario s
WHERE t.scenario_id = s.id AND s.title = 'Air Quality Detective' AND t.title = 'Find Temperature Sensors';

UPDATE task t
SET expected_result_description = 'Two columns: the name of each device and the title of its temperature sensor.'
FROM scenario s
WHERE t.scenario_id = s.id AND s.title = 'Air Quality Detective' AND t.title = 'Connect Sensors to Stations';

UPDATE task t
SET title = 'Check Suspiciously Hot Readings',
    description = $$Some citizens say their street gets really hot. Let's check the readings! Join the <code>measurement</code> table with <code>sensor</code> and find all measurements from sensors whose <code>title</code> is exactly <code>'Temperatur'</code> with a <code>value</code> <strong>above 30</strong> °C. Display <code>sensor_id</code>, <code>value</code> and <code>time</code>, newest first.<br><br><i class="bi bi-info-circle text-primary"></i> <strong>Tip:</strong> The measurement table contains millions of rows. Using <code>=</code> (exact match) instead of <code>LIKE '%...%'</code> lets the database find the right sensors much faster. Comparison operators like <code>&gt;</code>, <code>&lt;</code>, <code>&gt;=</code> work on numbers: <code>value &gt; 30</code>.<br><br><i class="bi bi-lightbulb text-warning"></i> <strong>Think about it:</strong> Are all of these readings real heat, or could some sensors be indoors, in direct sunlight, or broken?$$,
    hint = $$Step 1: FROM measurement m JOIN sensor s ON m.sensor_id = s.id connects each reading with its sensor. Step 2: WHERE s.title = 'Temperatur' AND m.value > 30 keeps only hot temperature readings. Step 3: SELECT m.sensor_id, m.value, m.time and finish with ORDER BY m.time DESC to see the newest first. Do not add a LIMIT: the task needs all matching readings.$$,
    sql_concepts = ARRAY['SELECT', 'JOIN', 'WHERE', 'Comparison operators', 'ORDER BY'],
    expected_result_description = 'All temperature readings above 30 °C with sensor id, value and time, newest first.',
    sample_solution = $$SELECT m.sensor_id, m.value, m.time FROM measurement m JOIN sensor s ON m.sensor_id = s.id WHERE s.title = 'Temperatur' AND m.value > 30 ORDER BY m.time DESC;$$
FROM scenario s
WHERE t.scenario_id = s.id AND s.title = 'Air Quality Detective'
  AND t.title IN ('Check Recent Temperatures', 'Check Suspiciously Hot Readings');

UPDATE task t
SET description = $$How many temperature sensors does each device have? Some boxes have many! Join the <code>sensor</code> and <code>device</code> tables, keep only sensors whose <code>title</code> contains 'Temperatur', and count the sensors per device <code>name</code>. Show only devices with <strong>at least 10</strong> temperature sensors: the device <code>name</code> and the count.<br><br><i class="bi bi-info-circle text-primary"></i> <strong>Tip:</strong> <code>WHERE</code> filters single rows <em>before</em> grouping. To filter <em>groups</em> after counting, use <code>HAVING</code>: for example <code>... GROUP BY exposure HAVING COUNT(*) &gt; 100</code> keeps only exposure types with more than 100 devices.<br><br><i class="bi bi-lightbulb text-warning"></i> <strong>Think about it:</strong> Some names like "Test" or "Home" appear here. Are these really single boxes, or several boxes with the same name?$$,
    hint = $$Step 1: FROM sensor s JOIN device d ON s.device_id = d.id. Step 2: WHERE s.title LIKE '%Temperatur%'. Step 3: GROUP BY d.name and SELECT d.name, COUNT(s.id). Step 4: after GROUP BY add HAVING COUNT(s.id) >= ___ (fill in the number from the task). You may add ORDER BY COUNT(s.id) DESC to see the biggest first.$$,
    sql_concepts = ARRAY['JOIN', 'GROUP BY', 'COUNT', 'HAVING'],
    expected_result_description = 'Every device name with 10 or more temperature sensors, together with its number of temperature sensors.',
    sample_solution = $$SELECT d.name AS device_name, COUNT(s.id) AS temp_sensor_count FROM sensor s JOIN device d ON s.device_id = d.id WHERE s.title LIKE '%Temperatur%' GROUP BY d.name HAVING COUNT(s.id) >= 10 ORDER BY temp_sensor_count DESC;$$
FROM scenario s
WHERE t.scenario_id = s.id AND s.title = 'Air Quality Detective' AND t.title = 'Temperature Sensors per Device';

-- Estimated times for the original scenarios (only where none is set yet).
UPDATE scenario s
SET estimated_time_minutes = v.minutes
FROM (VALUES
  ('Getting Started with SQL', 20),
  ('Air Quality Detective', 30),
  ('Sensor Network Analyst', 25)
) AS v(title, minutes)
WHERE s.title = v.title AND s.estimated_time_minutes IS NULL;

COMMIT;
