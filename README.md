# openSenseMap Edu

An interactive, web-based SQL learning tool built on real environmental sensor data from [openSenseMap](https://opensensemap.org). It was developed as part of a Master's thesis in Geoinformatics and Spatial Data Science at the Institute for Geoinformatics (ifgi), University of Münster, and extends the NRW DatabaseConnector framework used in schools across North Rhine-Westphalia.

Students learn SQL through story-based scenarios: they locate sensor stations, filter and join their data, hunt down faulty readings and analyse air quality. Query results that contain coordinates are drawn on a map.

---

## Learning Scenarios

Seven scenarios with 34 tasks, from first `SELECT` to subqueries:

| # | Scenario | Level | Tasks | Time | SQL topics |
|---|---|---|---|---|---|
| 1 | 🎓 Getting Started with SQL | Beginner | 6 | 20 min | `SELECT`, `WHERE`, `LIKE`, `LIMIT`, `COUNT` |
| 2 | 🕵️ Air Quality Detective | Intermediate | 5 | 30 min | `JOIN`, `GROUP BY`, `HAVING`, `ORDER BY`, views |
| 3 | 🔍 Sensor Network Analyst | Advanced | 3 | 25 min | `GROUP BY`, `AVG`, `ORDER BY`, subqueries |
| 4 | 🗺️ Sensor Map of Münster | Beginner | 6 | 25 min | `BETWEEN`, `AND`, `COUNT`, sorting, arrays, maps |
| 5 | 🩺 Sensor Doctor | Intermediate | 5 | 30 min | `MIN`/`MAX`, `OR`, `DISTINCT`, three-table `JOIN`, `NOT BETWEEN` |
| 6 | 😷 Fine Dust Alarm | Advanced | 5 | 40 min | `AVG`, `ROUND`, `HAVING`, `CASE`, `EXTRACT` |
| 7 | 📻 School Radio Weather Report | Expert | 4 | 45 min | subqueries in `WHERE`/`HAVING`, `CASE` with `GROUP BY` |

---

## Features

### SQL learning
- **Task workspace:** SQL editor (CodeMirror) with syntax highlighting, `Ctrl+Enter` to run, optional hints and a database schema diagram.
- **Automatic checking:** runs the task's sample solution live and compares row count, column count and values. Row order and column names don't matter.
- **Feedback:** explains SQL errors and how a result differs from the expected one.
- **SQL Playground:** free experimentation outside the scenarios.

### Map view
- Appears when a result contains latitude and longitude columns, and zooms to fit the results.
- Clustered markers, coloured by exposure (`indoor`, `outdoor`, `mobile`).
- Clicking a marker shows the station's query results in a popup.

### Accounts and progress
- Scenarios and the playground work without an account; logging in saves progress.
- Logged-in users get per-task checkmarks, points, a dashboard and their submission history.

| Role | Access |
|---|---|
| `STUDENT` | Scenarios, dashboard and history |
| `TEACHER` | Currently the same as `STUDENT` |
| `ADMIN` | Also the admin area: create, edit and publish scenarios, and manage tasks and users |

### Query restrictions
- Student SQL runs as a separate database user, `edu_query`, that can only read sensor data. The app won't start if that user can read account data.
- A single `SELECT` statement per query, run on a read-only connection with a 10-second timeout.
- At most 500 rows are displayed; checking uses the full result.

### Languages
- The interface is available in English (default) and German. The language menu in the navbar switches it; the choice is kept in a `lang` cookie for a year. A link can also set it with `?lang=de` or `?lang=en`.
- All interface text lives in `src/main/resources/messages.properties` (English) and `messages_de.properties` (German). Every key must exist in both files.
- Scenario and task content (titles, descriptions, hints) comes from the database and is shown as stored; it is not translated.

---

## Tech Stack

| Layer | Technology |
|---|---|
| Backend | Java, Spring Boot 3.5, Spring Security |
| Database | PostgreSQL 17 with PostGIS, Spring Data JPA / Hibernate |
| Frontend | Thymeleaf, Bootstrap 5, CodeMirror 5 |
| Maps | Leaflet, Leaflet.MarkerCluster |
| Build and deployment | Maven, Docker, GitHub Actions |

---

## Database

One PostgreSQL database holds both the sensor data and the application data.

**openSenseMap data**
- `device`: senseBox stations, with name, exposure, model and coordinates
- `sensor`: the sensors belonging to each device
- `measurement`: sensor readings from the last 24 hours
- `location`, `device_to_location`: device positions
- `view_devices`, `view_sensors`, `view_measurements`, `view_recent_measurements`: simplified views for queries

**Application data**
- `edu_user`: accounts and roles
- `scenario`, `task`: learning content, including hints and sample solutions
- `query_submission`: submitted queries and their results
- `user_progress`: progress and score per scenario

---

## Getting Started

### Prerequisites
- JDK 21 (used by CI and Docker)
- PostgreSQL 17 with PostGIS
- A PostgreSQL database (local or hosted, e.g. Supabase)

### Run locally

1. **Clone the repository**
   ```bash
   git clone https://github.com/JerryVincent/opensensemap-edu.git
   cd opensensemap-edu
   ```

2. **Create the `edu_query` role** (must exist before `schema.sql`, which references it in RLS policies)
   ```sql
   CREATE ROLE edu_query LOGIN PASSWORD 'a-long-random-password';
   ```

3. **Create the database tables**
   ```bash
   psql -h localhost -U your_username -d opensensemap_edu -f sql/schema.sql
   ```
   This creates all tables, indexes, views, enables Row Level Security on all tables, and creates RLS policies for `edu_query`. Safe to run on a fresh database. Requires PostgreSQL 14+.

4. **Set your database connection** in `src/main/resources/application.properties`
   ```properties
   spring.datasource.url=jdbc:postgresql://localhost:5432/opensensemap_edu
   spring.datasource.username=your_username
   spring.datasource.password=your_password
   ```

5. **Configure the restricted student query role**
   ```bash
   export EDU_QUERY_PASSWORD='a-long-random-password'   # same password from step 2
   psql -h localhost -U your_username -d opensensemap_edu -f sql/secure_student_queries.sql
   ```
   > **Note:** This script uses psql-specific commands (`\set`, `\getenv`, `\gexec`) and must be run with `psql`, not pgAdmin or other GUI tools. On Windows, use `set` instead of `export`.

   Save the same password as an environment variable for the app:
   ```bash
   export EDU_QUERY_PASSWORD='a-long-random-password'
   ```
   Or on Windows: `set EDU_QUERY_PASSWORD=a-long-random-password`

6. **Add the latest scenarios and fixes** (safe to run more than once)
   ```bash
   psql -h localhost -U your_username -d opensensemap_edu -f sql/update_remote.sql
   ```

7. **Start the app** (on Windows, use `mvnw.cmd`)
   ```bash
   ./mvnw spring-boot:run
   ```

8. Open <http://localhost:8080>

> **Sensor data:** On first startup, if the `device` table is empty, the `DataImportService` automatically fetches live senseBox data (devices, sensors and measurements) from the [openSenseMap API](https://api.opensensemap.org). This runs in a background thread and takes a few minutes to complete. No manual data import is needed.

### Default accounts

Created automatically on startup. **Change these passwords before deploying publicly.**

| Username | Password | Role |
|---|---|---|
| `admin` | `admin123` | `ADMIN` |
| `student` | `student123` | `STUDENT` |

### SQL scripts

**Important:** Run scripts in this order: create `edu_query` role → `schema.sql` → `secure_student_queries.sql` → `update_remote.sql`

| Script | Purpose |
|---|---|
| `sql/schema.sql` | Creates all tables, indexes, views, RLS and policies. Requires the `edu_query` role to exist first |
| `sql/secure_student_queries.sql` | Configures the `edu_query` role, creates `student_data` schema with filtered views. Requires `psql` (not pgAdmin) |
| `sql/update_remote.sql` | All scenario content (both scripts below) in one file, for local or deployed databases |
| `sql/additional_scenarios.sql` | Adds scenarios 4–7 |
| `sql/fix_existing_tasks.sql` | Corrects tasks and fills in missing times for scenarios 1–3 |

---

## Deployment

The `Dockerfile` builds and runs the app. Set these environment variables:

| Variable | Value |
|---|---|
| `SPRING_PROFILES_ACTIVE` | `production` |
| `SPRING_DATASOURCE_URL` | JDBC URL, e.g. `jdbc:postgresql://host:5432/dbname` |
| `SPRING_DATASOURCE_USERNAME` | Database user |
| `SPRING_DATASOURCE_PASSWORD` | Database password |
| `EDU_QUERY_USERNAME` | Username for `edu_query` pool. Plain `edu_query` for direct connections; for Supabase pooler use `edu_query.<project-ref>` |
| `EDU_QUERY_PASSWORD` | Password of the `edu_query` database user (required) |
| `PORT` | Optional; defaults to `10000` |

Before the first deployment:
1. Create the `edu_query` role on the database
2. Run `sql/schema.sql` to create tables, views and RLS policies
3. Run `sql/secure_student_queries.sql` to configure the role and filtered views

To update the content of a deployed database:

```bash
psql "<connection URL>" -f sql/update_remote.sql
```

GitHub Actions builds every push and pull request to `main`. Tests are currently skipped.

---

## Data Synchronization

The `DataImportService` automatically populates the database with live openSenseMap data:

- **When it runs:** on application startup, if the `device` table is empty. It runs in a background thread so it does not block the web server.
- **What it fetches:** devices (senseBoxes) from several regions via the [openSenseMap API](https://api.opensensemap.org), their sensors and recent measurements.
- **How much:** up to 50 devices per region, covering areas around Münster, Berlin, Munich, Hamburg and other German cities.

To re-import, delete the contents of the `device`, `sensor` and `measurement` tables and restart the app.

---

## Thesis Research Context

This platform forms the technical artifact of an M.Sc. thesis completed within the **Geoinformatics and Spatial Data Science** framework at the Institute for Geoinformatics (ifgi), University of Münster. 

The research evaluates the **feasibility and student reception** of using authentic spatial data streams to fulfill standard secondary database curriculum requirements. Student motivational feedback and workspace experiences were collected during an empirical user study conducted at the **Ratsgymnasium Münster**. 

The evaluation framework leverages an adapted **ICODE_MS questionnaire instrument**, grounded firmly in psychological goal-orientation theory and styled after German educational motivation tracking standards (SELLMO). 

---

## License & Acknowledgments

- **Development Context:** This project was engineered strictly as academic master's thesis work. Contact the author directly for operational deployment permissions or licensing requests.
- **openSenseMap Platform:** Core environmental datasets are provided via open API models by the [openSenseLab gGMBH](https://opensenselab.org/) and [re:edu / Reedu GmbH & Co. KG](https://reedu.de/).
- **Institutional Supervision:** Academic engineering direction and research facilities were provided by the **Institute for Geoinformatics (ifgi), University of Münster**.
- **Curricular Foundation:** Technical core designs extend the standard pedagogical Java logic formulated by the **NRW DatabaseConnector** framework distributed by QUA-LiS NRW.
