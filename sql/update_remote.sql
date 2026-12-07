-- =====================================================================
-- openSenseMap Edu - Update a database to the latest scenarios & tasks
-- =====================================================================
-- Combines sql/additional_scenarios.sql and sql/fix_existing_tasks.sql.
-- Safe to run more than once: existing scenarios/tasks are skipped
-- (inserts) or set to the same values again (updates).
--
--   psql "<connection URL>" -f sql/update_remote.sql
-- =====================================================================

-- Text contains umlauts and emoji; make sure they arrive correctly.
SET client_encoding = 'UTF8';

-- If rows were ever imported with explicit ids, the id sequences may lag
-- behind; move them past the current maximum so new inserts can't collide.
SELECT setval(pg_get_serial_sequence('scenario', 'id'), COALESCE((SELECT MAX(id) FROM scenario), 0) + 1, false);
SELECT setval(pg_get_serial_sequence('task', 'id'), COALESCE((SELECT MAX(id) FROM task), 0) + 1, false);

-- ===================== Part 1: new scenarios and tasks =====================
BEGIN;

-- ---------------------------------------------------------------------
-- Scenarios
-- ---------------------------------------------------------------------
INSERT INTO scenario (title, description, story_context, role, difficulty_level,
                      learning_objectives, estimated_time_minutes, icon,
                      created_at, updated_at, is_published, order_index)
SELECT v.title, v.description, v.story_context, v.role, v.difficulty_level,
       v.learning_objectives, v.estimated_time_minutes, v.icon,
       now(), now(), true, v.order_index
FROM (VALUES
  ('Sensor Map of Münster',
   'Put your own city on the map: find, filter and count the senseBoxes around Münster.',
   $$The school newspaper is writing an article called "Who is measuring our air?". As the junior geo-reporter you need facts: where are the senseBoxes in Münster, which of them are outside, and how does Münster compare with other places? Every query that returns latitude and longitude is drawn on the map, so you will see your results right away.$$,
   'Junior Geo-Reporter', 1,
   ARRAY['Filtering ranges with BETWEEN', 'Combining conditions with AND', 'Counting rows with COUNT(*)', 'Sorting with ORDER BY and LIMIT', 'Reading results on a map'],
   25, '🗺️', 4),

  ('Sensor Doctor',
   'Real sensors make real mistakes. Track down impossible values and messy data before anyone trusts them.',
   $$A local newspaper reported "Münster region hit by 167,000 °C heat wave!" Of course that is nonsense: a broken sensor sent garbage. The openSenseMap team has asked you, their new Data Quality Inspector, to examine the patients: find impossible readings, identify the faulty stations and discover how inconsistently people type units. Good data scientists always check their data before drawing conclusions.$$,
   'Data Quality Inspector', 2,
   ARRAY['Finding extremes with MIN and MAX', 'Combining conditions with OR', 'Removing duplicates with DISTINCT', 'Joining three tables', 'Excluding ranges with NOT BETWEEN'],
   30, '🩺', 5),

  ('Fine Dust Alarm',
   'Does the air in Germany stay below the EU fine dust limit? Calculate averages, compare stations and rate air quality like a health office.',
   $$Fine dust (PM10 = particles smaller than 10 micrometres) gets deep into our lungs. The EU says the daily average of PM10 should not be above 50 µg/m³. The city health office wants a report: how polluted is the air on average, which stations are above the limit, and when during the day is the air worst? Remember the lesson of the Sensor Doctor: always filter out impossible values first!$$,
   'Health Office Analyst', 3,
   ARRAY['Calculating averages with AVG and ROUND', 'Grouping data with GROUP BY', 'Filtering groups with HAVING', 'Labelling values with CASE', 'Working with time using EXTRACT'],
   40, '😷', 6),

  ('School Radio Weather Report',
   'Prepare the weather segment for the school radio: coldest places, warmer-than-average stations and a big city temperature showdown.',
   $$Every Monday the school radio broadcasts a weather report, and this week it is your turn. Instead of copying a weather app, you will use real measurements from hundreds of senseBoxes. Your producer wants three things: the coldest spot in the network, a list of stations that are warmer than average, and a showdown between Münster, Berlin, Hamburg and München. To answer these you need queries inside queries (subqueries).$$,
   'Weather Reporter', 4,
   ARRAY['Subqueries in WHERE', 'Subqueries in HAVING', 'Comparing with an overall average', 'Grouping by a CASE expression'],
   45, '📻', 7)
) AS v(title, description, story_context, role, difficulty_level, learning_objectives,
       estimated_time_minutes, icon, order_index)
WHERE NOT EXISTS (SELECT 1 FROM scenario s WHERE s.title = v.title);

-- ---------------------------------------------------------------------
-- Tasks
-- ---------------------------------------------------------------------
INSERT INTO task (scenario_id, task_order, title, description, hint, sql_concepts,
                  expected_result_description, sample_solution, validation_query,
                  points, created_at)
SELECT sc.id, v.task_order, v.title, v.description, v.hint, v.sql_concepts,
       v.expected, v.solution, NULL, v.points, now()
FROM (VALUES

-- =====================================================================
-- Scenario 4: Sensor Map of Münster (Beginner)
-- =====================================================================
('Sensor Map of Münster', 1, 'Draw a Box Around Münster',
 $$Let's find the senseBoxes in Münster! A simple way to describe an area on a map is a <strong>rectangle</strong>: everything between two latitudes (south–north) and two longitudes (west–east). Münster lies roughly between latitude <strong>51.90 and 52.00</strong> and longitude <strong>7.55 and 7.70</strong>.<br><br>Query the <code>view_devices</code> view and show the <code>name</code>, <code>latitude</code>, <code>longitude</code> and <code>exposure</code> of all devices inside this rectangle.<br><br><i class="bi bi-info-circle text-primary"></i> <strong>Tip:</strong> <code>BETWEEN</code> checks whether a value lies in a range (both ends included). For example <code>sensor_count BETWEEN 3 AND 5</code> is the same as <code>sensor_count &gt;= 3 AND sensor_count &lt;= 5</code>. You can combine two conditions with <code>AND</code>: both must be true.<br><br><i class="bi bi-geo-alt text-success"></i> Because your result contains latitude and longitude, it will appear on the map. Can you spot your school?$$,
 $$You need two BETWEEN conditions joined by AND. Fill in the blanks: SELECT name, latitude, longitude, exposure FROM view_devices WHERE latitude BETWEEN ___ AND ___ AND longitude BETWEEN ___ AND ___; Remember: latitude is the north-south value (around 51.9 for Münster) and longitude is the east-west value (around 7.6).$$,
 ARRAY['SELECT', 'WHERE', 'BETWEEN', 'AND'],
 'All active senseBoxes inside the Münster rectangle with their name, coordinates and exposure, shown as markers on the map.',
 $$SELECT name, latitude, longitude, exposure FROM view_devices WHERE latitude BETWEEN 51.90 AND 52.00 AND longitude BETWEEN 7.55 AND 7.70;$$,
 15),

('Sensor Map of Münster', 2, 'Only the Outdoor Boxes',
 $$For the article we only care about <strong>outdoor</strong> air. Some senseBoxes hang in classrooms or living rooms (indoor) and would give a wrong picture.<br><br>Take your query from the previous task and add a third condition so that only devices with <code>exposure</code> = 'outdoor' remain. Keep the same four columns: <code>name</code>, <code>latitude</code>, <code>longitude</code>, <code>exposure</code>.<br><br><i class="bi bi-info-circle text-primary"></i> <strong>Tip:</strong> You can chain as many conditions with <code>AND</code> as you like: <code>WHERE a AND b AND c</code>. Text values need single quotes: <code>'outdoor'</code>.$$,
 $$Copy your query from task 1 and add one more line at the end of the WHERE clause: ... AND exposure = 'outdoor'; Look at the map legend afterwards: all markers should now have the outdoor colour.$$,
 ARRAY['WHERE', 'BETWEEN', 'AND', 'String comparison'],
 'Only the outdoor senseBoxes inside the Münster rectangle (fewer markers than in task 1).',
 $$SELECT name, latitude, longitude, exposure FROM view_devices WHERE latitude BETWEEN 51.90 AND 52.00 AND longitude BETWEEN 7.55 AND 7.70 AND exposure = 'outdoor';$$,
 15),

('Sensor Map of Münster', 3, 'How Many in Münster?',
 $$A newspaper article needs numbers! Instead of listing the devices, <strong>count</strong> how many active senseBoxes (indoor <em>and</em> outdoor) are inside the Münster rectangle.<br><br><i class="bi bi-info-circle text-primary"></i> <strong>Tip:</strong> <code>COUNT(*)</code> counts the rows that are left after the <code>WHERE</code> filter. For example <code>SELECT COUNT(*) FROM view_devices WHERE exposure = 'mobile'</code> counts all mobile boxes. Your result will be a single number.$$,
 $$Replace the column list of your task 1 query with COUNT(*): SELECT COUNT(*) FROM view_devices WHERE latitude BETWEEN ... AND ... AND longitude BETWEEN ... AND ...; Do not add the exposure filter this time.$$,
 ARRAY['COUNT', 'WHERE', 'BETWEEN'],
 'One row with one number: the number of active senseBoxes in the Münster rectangle.',
 $$SELECT COUNT(*) FROM view_devices WHERE latitude BETWEEN 51.90 AND 52.00 AND longitude BETWEEN 7.55 AND 7.70;$$,
 10),

('Sensor Map of Münster', 4, 'Münster vs. Berlin',
 $$Is Münster a senseBox city? Let's compare it with the capital. Berlin lies roughly between latitude <strong>52.40 and 52.65</strong> and longitude <strong>13.15 and 13.65</strong>.<br><br>Count the active senseBoxes inside the Berlin rectangle.<br><br><i class="bi bi-info-circle text-primary"></i> <strong>Think about it:</strong> Berlin has about 12 times as many inhabitants as Münster. Does it also have 12 times as many senseBoxes? Write both numbers down for the article.$$,
 $$This is the same query as in task 3, you only need to change the four numbers. Latitude BETWEEN 52.40 AND 52.65, longitude BETWEEN 13.15 AND 13.65.$$,
 ARRAY['COUNT', 'WHERE', 'BETWEEN'],
 'One number: the number of active senseBoxes in the Berlin rectangle.',
 $$SELECT COUNT(*) FROM view_devices WHERE latitude BETWEEN 52.40 AND 52.65 AND longitude BETWEEN 13.15 AND 13.65;$$,
 10),

('Sensor Map of Münster', 5, 'The Northernmost senseBox in Germany',
 $$Fun fact hunt: which active senseBox is the furthest <strong>north</strong> in Germany? Germany fits roughly into latitude <strong>47.2 to 55.1</strong> and longitude <strong>5.8 to 15.1</strong>.<br><br>Show the <code>name</code>, <code>latitude</code> and <code>longitude</code> of the <strong>one</strong> device inside this rectangle with the highest latitude.<br><br><i class="bi bi-info-circle text-primary"></i> <strong>Tip:</strong> <code>ORDER BY column DESC</code> sorts from the highest to the lowest value, and <code>LIMIT 1</code> keeps only the first row. Together they find the "top 1". Example: <code>SELECT name, sensor_count FROM view_devices ORDER BY sensor_count DESC LIMIT 1</code> finds the box with the most sensors.$$,
 $$Start with SELECT name, latitude, longitude FROM view_devices, add a WHERE with the two Germany BETWEEN conditions, then end with ORDER BY latitude DESC LIMIT 1; ORDER BY and LIMIT always come after WHERE. Bigger latitude = further north.$$,
 ARRAY['WHERE', 'BETWEEN', 'ORDER BY', 'DESC', 'LIMIT'],
 'Exactly one row: the name and coordinates of the northernmost active senseBox in Germany. Zoom out on the map: where is it?',
 $$SELECT name, latitude, longitude FROM view_devices WHERE latitude BETWEEN 47.2 AND 55.1 AND longitude BETWEEN 5.8 AND 15.1 ORDER BY latitude DESC LIMIT 1;$$,
 20),

('Sensor Map of Münster', 6, 'Boxes Built by Schools',
 $$Many senseBoxes were built by school classes like yours! Their owners often add the tag <code>'edu'</code>. Tags are stored in the <code>tags</code> column of the <code>device</code> table. This column is special: it is a <strong>list</strong> (an array) that can hold several tags at once, e.g. <code>{edu,Münster,Schule}</code>.<br><br>Find all devices that have the tag 'edu' <strong>and</strong> whose <code>status</code> is 'active'. Show <code>name</code>, <code>latitude</code>, <code>longitude</code> and <code>exposure</code>.<br><br><i class="bi bi-info-circle text-primary"></i> <strong>Tip:</strong> To check whether a list contains a value, write <code>'value' = ANY(list_column)</code>. For example <code>'bike' = ANY(tags)</code> finds devices tagged "bike". The <code>device</code> table also contains old boxes, which is why you need the status filter.$$,
 $$Use the device table this time, not view_devices. Fill in the blanks: SELECT name, latitude, longitude, exposure FROM device WHERE status = '___' AND '___' = ANY(tags);$$,
 ARRAY['WHERE', 'AND', 'ANY', 'Arrays'],
 'All active senseBoxes tagged "edu", shown on the map. Some of them are far away from Germany!',
 $$SELECT name, latitude, longitude, exposure FROM device WHERE status = 'active' AND 'edu' = ANY(tags);$$,
 20),

-- =====================================================================
-- Scenario 5: Sensor Doctor (Intermediate)
-- =====================================================================
('Sensor Doctor', 1, 'Check the Thermometers',
 $$Time for a check-up! What are the lowest and the highest temperature values in the whole <code>measurement</code> table?<br><br>The measurement table only stores a <code>sensor_id</code> and a <code>value</code>, so you have to <code>JOIN</code> it with <code>sensor</code> to know which values are temperatures. Use only sensors whose <code>title</code> is exactly <code>'Temperatur'</code> (German for temperature). Show two columns: the <code>MIN</code> and the <code>MAX</code> of <code>value</code>.<br><br><i class="bi bi-info-circle text-primary"></i> <strong>Tip:</strong> <code>MIN(column)</code> and <code>MAX(column)</code> return the smallest and largest value. You can use both in one SELECT: <code>SELECT MIN(sensor_count), MAX(sensor_count) FROM view_devices</code>.<br><br><i class="bi bi-exclamation-triangle text-warning"></i> Use <code>=</code> and not <code>LIKE</code> here: the measurement table is huge and an exact match keeps your query fast.$$,
 $$Step 1: FROM measurement m JOIN sensor s ON m.sensor_id = s.id connects every value with its sensor. Step 2: WHERE s.title = 'Temperatur' keeps only temperature values. Step 3: SELECT MIN(m.value), MAX(m.value). Look at the result: are these temperatures possible on Earth?$$,
 ARRAY['JOIN', 'WHERE', 'MIN', 'MAX'],
 'One row with two numbers: the lowest and the highest temperature value. At least one of them should look very suspicious!',
 $$SELECT MIN(m.value), MAX(m.value) FROM measurement m JOIN sensor s ON m.sensor_id = s.id WHERE s.title = 'Temperatur';$$,
 15),

('Sensor Doctor', 2, 'Count the Impossible Values',
 $$The coldest temperature ever measured on Earth was about −89 °C (Antarctica), the hottest about 57 °C (Death Valley). Where people live, a senseBox should never report less than <strong>−50 °C</strong> or more than <strong>60 °C</strong>.<br><br>Count how many 'Temperatur' measurements are <strong>below −50 or above 60</strong>.<br><br><i class="bi bi-info-circle text-primary"></i> <strong>Tip:</strong> <code>OR</code> means "at least one condition is true". When you mix <code>AND</code> and <code>OR</code>, put the OR part in <strong>brackets</strong>, otherwise SQL combines them differently than you expect: <code>WHERE s.title = 'Temperatur' AND (m.value &lt; -50 OR m.value &gt; 60)</code>.$$,
 $$Keep the JOIN from task 1. Replace MIN/MAX with COUNT(*), and extend the WHERE clause: WHERE s.title = 'Temperatur' AND (m.value < ___ OR m.value > ___); Try it once without the brackets and compare the number: why is it different?$$,
 ARRAY['JOIN', 'COUNT', 'OR', 'Brackets'],
 'One number: how many temperature measurements are impossible.',
 $$SELECT COUNT(*) FROM measurement m JOIN sensor s ON m.sensor_id = s.id WHERE s.title = 'Temperatur' AND (m.value < -50 OR m.value > 60);$$,
 20),

('Sensor Doctor', 3, 'Find the Sick Stations',
 $$Which senseBoxes sent those impossible temperatures? Now you need <strong>three</strong> tables: <code>measurement</code> → <code>sensor</code> → <code>device</code>.<br><br>Show the <code>name</code>, <code>latitude</code> and <code>longitude</code> of every device that sent at least one 'Temperatur' value below −50 or above 60. Each device should appear <strong>only once</strong>.<br><br><i class="bi bi-info-circle text-primary"></i> <strong>Tip:</strong> A faulty box sends a wrong value every few minutes, so it would appear many times in your result. <code>SELECT DISTINCT</code> removes duplicate rows: <code>SELECT DISTINCT exposure FROM view_devices</code> lists each exposure only once.$$,
 $$Add a second JOIN: ... JOIN device d ON s.device_id = d.id. Then start your query with SELECT DISTINCT d.name, d.latitude, d.longitude and keep the WHERE clause from task 2 (including the brackets!).$$,
 ARRAY['JOIN', 'DISTINCT', 'OR', 'Three tables'],
 'A list of faulty stations, each one only once, shown on the map. Are the faulty boxes in one region or spread everywhere?',
 $$SELECT DISTINCT d.name, d.latitude, d.longitude FROM measurement m JOIN sensor s ON m.sensor_id = s.id JOIN device d ON s.device_id = d.id WHERE s.title = 'Temperatur' AND (m.value < -50 OR m.value > 60);$$,
 25),

('Sensor Doctor', 4, 'Humidity Over 100 %?',
 $$Relative humidity tells how much water vapour is in the air, in percent. It can only be between <strong>0 and 100 %</strong>. In openSenseMap these sensors are called <code>'rel. Luftfeuchte'</code>.<br><br>Count all 'rel. Luftfeuchte' measurements whose value is <strong>not</strong> between 0 and 100.<br><br><i class="bi bi-info-circle text-primary"></i> <strong>Tip:</strong> <code>NOT BETWEEN</code> is the opposite of <code>BETWEEN</code>: <code>value NOT BETWEEN 0 AND 100</code> is true for −6 or 118, but false for 0, 55 or 100. It is a shorter way to write <code>(value &lt; 0 OR value &gt; 100)</code>.$$,
 $$Same structure as task 2, two changes: the sensor title is 'rel. Luftfeuchte' (with the dot and the space!) and the value condition is m.value NOT BETWEEN 0 AND 100.$$,
 ARRAY['JOIN', 'COUNT', 'NOT BETWEEN'],
 'One number: how many humidity values are physically impossible.',
 $$SELECT COUNT(*) FROM measurement m JOIN sensor s ON m.sensor_id = s.id WHERE s.title = 'rel. Luftfeuchte' AND m.value NOT BETWEEN 0 AND 100;$$,
 15),

('Sensor Doctor', 5, 'Same Sensor, Many Different Units',
 $$Last diagnosis: air pressure sensors (<code>'Luftdruck'</code>). Everybody who sets up a senseBox types the <code>unit</code> by hand. Let's see how consistent people are!<br><br>From the <code>sensor</code> table, show every different <code>unit</code> used by sensors with the title 'Luftdruck' and <strong>how many sensors</strong> use it. Sort with the most common unit first.<br><br><i class="bi bi-info-circle text-primary"></i> <strong>Tip:</strong> <code>GROUP BY unit</code> puts all rows with the same unit into one group, and <code>COUNT(*)</code> then counts each group: <code>SELECT exposure, COUNT(*) FROM view_devices GROUP BY exposure</code> counts the boxes per exposure type.<br><br><i class="bi bi-lightbulb text-warning"></i> <strong>Think about it:</strong> 1 hPa = 100 Pa. What would happen if you calculated the average air pressure of all these sensors together?$$,
 $$You don't need the measurement table here. Fill in: SELECT unit, COUNT(*) FROM sensor WHERE title = '___' GROUP BY ___ ORDER BY COUNT(*) DESC;$$,
 ARRAY['WHERE', 'GROUP BY', 'COUNT', 'ORDER BY'],
 'One row per unit spelling (Pa, hPa, mbar, hpa, ...) with the number of sensors using it.',
 $$SELECT unit, COUNT(*) FROM sensor WHERE title = 'Luftdruck' GROUP BY unit ORDER BY COUNT(*) DESC;$$,
 20),

-- =====================================================================
-- Scenario 6: Fine Dust Alarm (Advanced)
-- =====================================================================
('Fine Dust Alarm', 1, 'The Real Average',
 $$What is the average PM10 value of all measurements? First, quickly try it <strong>without any cleaning</strong>: join <code>measurement</code> with <code>sensor</code>, keep sensors with title <code>'PM10'</code> and calculate <code>AVG(m.value)</code>. Remember the number.<br><br>Now the real task: calculate the average again, but only use values <strong>between 0 and 1000</strong> (fine dust can't be negative, and values above 1000 µg/m³ are sensor errors). Round the result to <strong>1 decimal place</strong>.<br><br><i class="bi bi-info-circle text-primary"></i> <strong>Tip:</strong> To round an average in PostgreSQL write <code>ROUND(AVG(m.value)::numeric, 1)</code>. The <code>::numeric</code> part converts the value into a number type that <code>ROUND</code> can handle with decimal places.<br><br><i class="bi bi-lightbulb text-warning"></i> <strong>Think about it:</strong> How much did a handful of broken sensors change the average?$$,
 $$Build it step by step: SELECT ROUND(AVG(m.value)::numeric, 1) FROM measurement m JOIN sensor s ON m.sensor_id = s.id WHERE s.title = 'PM10' AND m.value BETWEEN ___ AND ___;$$,
 ARRAY['AVG', 'ROUND', 'JOIN', 'BETWEEN'],
 'One number with one decimal place: the cleaned average PM10 value in µg/m³. It should be much smaller than the uncleaned one.',
 $$SELECT ROUND(AVG(m.value)::numeric, 1) FROM measurement m JOIN sensor s ON m.sensor_id = s.id WHERE s.title = 'PM10' AND m.value BETWEEN 0 AND 1000;$$,
 20),

('Fine Dust Alarm', 2, 'Indoor, Outdoor, Mobile',
 $$Is the air inside better than outside? Calculate the cleaned average PM10 value (0–1000, rounded to 1 decimal) <strong>for each exposure type</strong>. Show two columns: <code>exposure</code> and the rounded average.<br><br>The exposure is stored in the <code>device</code> table, so you need all three tables: <code>measurement</code> → <code>sensor</code> → <code>device</code>.<br><br><i class="bi bi-info-circle text-primary"></i> <strong>Tip:</strong> With <code>GROUP BY</code>, the AVG is calculated separately for each group instead of once for everything. Every column in SELECT that is not inside AVG/COUNT/... must appear in GROUP BY.$$,
 $$Take your task 1 query, add JOIN device d ON s.device_id = d.id, put d.exposure in front of the ROUND(...) in the SELECT list, and finish with GROUP BY d.exposure;$$,
 ARRAY['JOIN', 'AVG', 'ROUND', 'GROUP BY'],
 'One row per exposure type (indoor, outdoor, mobile) with its average PM10 value.',
 $$SELECT d.exposure, ROUND(AVG(m.value)::numeric, 1) FROM measurement m JOIN sensor s ON m.sensor_id = s.id JOIN device d ON s.device_id = d.id WHERE s.title = 'PM10' AND m.value BETWEEN 0 AND 1000 GROUP BY d.exposure;$$,
 20),

('Fine Dust Alarm', 3, 'Above the EU Limit',
 $$Now the most important question for the health office: which stations have an average PM10 value <strong>above 50 µg/m³</strong> (the EU daily limit)?<br><br>For each device show <code>name</code>, <code>latitude</code>, <code>longitude</code> and the cleaned average PM10 rounded to 1 decimal. Only keep devices whose (unrounded) average is greater than 50.<br><br><i class="bi bi-info-circle text-primary"></i> <strong>Tip:</strong> <code>WHERE</code> filters single rows <em>before</em> grouping, so it can't see averages. To filter <em>groups</em> after grouping, use <code>HAVING</code>: <code>... GROUP BY d.name HAVING COUNT(*) &gt; 10</code>. Here you need <code>HAVING AVG(m.value) &gt; 50</code>.$$,
 $$Order matters: SELECT ... FROM ... JOIN ... JOIN ... WHERE (title and 0-1000 filter) GROUP BY d.name, d.latitude, d.longitude HAVING AVG(m.value) > 50; All three device columns from SELECT must be in GROUP BY.$$,
 ARRAY['GROUP BY', 'HAVING', 'AVG', 'ROUND'],
 'A list of stations above the EU limit with their average PM10 value, shown on the map. Where are the hot spots?',
 $$SELECT d.name, d.latitude, d.longitude, ROUND(AVG(m.value)::numeric, 1) AS avg_pm10 FROM measurement m JOIN sensor s ON m.sensor_id = s.id JOIN device d ON s.device_id = d.id WHERE s.title = 'PM10' AND m.value BETWEEN 0 AND 1000 GROUP BY d.name, d.latitude, d.longitude HAVING AVG(m.value) > 50;$$,
 30),

('Fine Dust Alarm', 4, 'Traffic Light for Münster',
 $$The health office wants a simple traffic light for every station in Münster (latitude 51.90–52.00, longitude 7.55–7.70):<ul><li><strong>'good'</strong> if the average PM10 is 20 or less</li><li><strong>'moderate'</strong> if it is 50 or less</li><li><strong>'poor'</strong> otherwise</li></ul>Show three columns: the device <code>name</code>, the cleaned average PM10 rounded to 1 decimal, and the rating. Use the cleaned values (0–1000) again.<br><br><i class="bi bi-info-circle text-primary"></i> <strong>Tip:</strong> <code>CASE</code> works like "if – else if – else" and creates a new column:<br><code>CASE WHEN sensor_count &gt;= 5 THEN 'big' WHEN sensor_count &gt;= 3 THEN 'medium' ELSE 'small' END AS size</code><br>SQL checks the WHEN lines from top to bottom and uses the first one that is true.$$,
 $$Structure: SELECT d.name, ROUND(AVG(m.value)::numeric, 1), CASE WHEN AVG(m.value) <= 20 THEN 'good' WHEN AVG(m.value) <= ___ THEN '___' ELSE '___' END AS rating FROM ... JOIN ... JOIN ... WHERE (PM10, 0-1000, and the four Münster BETWEEN conditions) GROUP BY d.name; Use the unrounded AVG(m.value) inside CASE.$$,
 ARRAY['CASE', 'AVG', 'GROUP BY', 'BETWEEN'],
 'One row per PM10 station in Münster with its average and a rating of good, moderate or poor.',
 $$SELECT d.name, ROUND(AVG(m.value)::numeric, 1) AS avg_pm10, CASE WHEN AVG(m.value) <= 20 THEN 'good' WHEN AVG(m.value) <= 50 THEN 'moderate' ELSE 'poor' END AS rating FROM measurement m JOIN sensor s ON m.sensor_id = s.id JOIN device d ON s.device_id = d.id WHERE s.title = 'PM10' AND m.value BETWEEN 0 AND 1000 AND d.latitude BETWEEN 51.90 AND 52.00 AND d.longitude BETWEEN 7.55 AND 7.70 GROUP BY d.name;$$,
 30),

('Fine Dust Alarm', 5, 'When Is the Air Worst?',
 $$Does fine dust change during the day, for example because of rush hour traffic or wood-burning stoves in the evening? Calculate the cleaned average PM10 value (rounded to 1 decimal) <strong>for every hour of the day</strong>.<br><br>Show two columns: the hour and the average.<br><br><i class="bi bi-info-circle text-primary"></i> <strong>Tip:</strong> <code>EXTRACT(HOUR FROM m.time)</code> takes only the hour (0–23) out of a timestamp. You can group by it just like a normal column: <code>GROUP BY EXTRACT(HOUR FROM m.time)</code>. Add <code>ORDER BY</code> the hour to read the result like a timeline.$$,
 $$Start from your task 1 query. Put EXTRACT(HOUR FROM m.time) AS hour in front of the ROUND(...) in SELECT, then add GROUP BY EXTRACT(HOUR FROM m.time) ORDER BY hour; Which hour has the highest value?$$,
 ARRAY['EXTRACT', 'GROUP BY', 'AVG', 'ORDER BY'],
 'One row per hour (up to 24 rows) with the average PM10 value in that hour.',
 $$SELECT EXTRACT(HOUR FROM m.time) AS hour, ROUND(AVG(m.value)::numeric, 1) AS avg_pm10 FROM measurement m JOIN sensor s ON m.sensor_id = s.id WHERE s.title = 'PM10' AND m.value BETWEEN 0 AND 1000 GROUP BY EXTRACT(HOUR FROM m.time) ORDER BY hour;$$,
 25),

-- =====================================================================
-- Scenario 7: School Radio Weather Report (Expert)
-- =====================================================================
('School Radio Weather Report', 1, 'Temperature Range of the Network',
 $$Every weather report starts with the extremes. Find the lowest and highest temperature measured by <strong>outdoor</strong> senseBoxes.<br><br>For a weather report we only trust realistic values: use sensors with title <code>'Temperatur'</code>, devices with exposure 'outdoor', and values <strong>between −35 and 45</strong>. Show two columns: <code>MIN</code> and <code>MAX</code> of the value.<br><br><i class="bi bi-info-circle text-primary"></i> <strong>Reminder:</strong> exposure lives in <code>device</code>, the title in <code>sensor</code> and the value in <code>measurement</code>, so you need to join all three.$$,
 $$FROM measurement m JOIN sensor s ON m.sensor_id = s.id JOIN device d ON s.device_id = d.id WHERE s.title = 'Temperatur' AND d.exposure = 'outdoor' AND m.value BETWEEN -35 AND 45; Then SELECT MIN(m.value), MAX(m.value).$$,
 ARRAY['JOIN', 'MIN', 'MAX', 'WHERE'],
 'One row with the lowest and the highest realistic outdoor temperature.',
 $$SELECT MIN(m.value), MAX(m.value) FROM measurement m JOIN sensor s ON m.sensor_id = s.id JOIN device d ON s.device_id = d.id WHERE s.title = 'Temperatur' AND d.exposure = 'outdoor' AND m.value BETWEEN -35 AND 45;$$,
 15),

('School Radio Weather Report', 2, 'Where Was It Coldest?',
 $$Now you know the lowest temperature, but <strong>where</strong> was it measured? You could copy the number from task 1 into a new query, but tomorrow the data will be different. Better: let SQL find the minimum itself with a <strong>subquery</strong>.<br><br>Show <code>name</code>, <code>latitude</code>, <code>longitude</code> and the <code>value</code> of the station(s) whose temperature equals the minimum from task 1. Use the same filters (Temperatur, outdoor). Use <code>DISTINCT</code>, because a station may have measured the same value several times.<br><br><i class="bi bi-info-circle text-primary"></i> <strong>Tip:</strong> A subquery is a complete query in brackets that is calculated first. Example: <code>SELECT name FROM view_devices WHERE sensor_count = (SELECT MAX(sensor_count) FROM view_devices)</code> finds the box(es) with the most sensors.$$,
 $$Outer query: SELECT DISTINCT d.name, d.latitude, d.longitude, m.value FROM measurement m JOIN sensor s ... JOIN device d ... WHERE s.title = 'Temperatur' AND d.exposure = 'outdoor' AND m.value = ( ... ); Inside the brackets paste your complete task 1 query, but select only MIN(m.value) and remove the semicolon. Tip: give the inner tables different short names (m2, s2, d2) so you don't mix them up.$$,
 ARRAY['Subquery', 'DISTINCT', 'JOIN', 'MIN'],
 'The station(s) with the coldest realistic outdoor temperature, shown on the map.',
 $$SELECT DISTINCT d.name, d.latitude, d.longitude, m.value FROM measurement m JOIN sensor s ON m.sensor_id = s.id JOIN device d ON s.device_id = d.id WHERE s.title = 'Temperatur' AND d.exposure = 'outdoor' AND m.value = (SELECT MIN(m2.value) FROM measurement m2 JOIN sensor s2 ON m2.sensor_id = s2.id JOIN device d2 ON s2.device_id = d2.id WHERE s2.title = 'Temperatur' AND d2.exposure = 'outdoor' AND m2.value BETWEEN -35 AND 45);$$,
 30),

('School Radio Weather Report', 3, 'Warmer Than Average',
 $$Your producer asks: "Which stations are warmer than the network average?"<br><br>For every outdoor station show <code>name</code> and its average 'Temperatur' value (only values between −35 and 45) rounded to 1 decimal. Keep only stations whose average is <strong>greater than the average of all realistic outdoor temperature values</strong>.<br><br><i class="bi bi-info-circle text-primary"></i> <strong>Tip:</strong> You can put a subquery inside <code>HAVING</code>, too: <code>HAVING AVG(m.value) &gt; (SELECT AVG(...) FROM ... WHERE ...)</code>. The subquery calculates one number (the overall average), and HAVING compares every station's average with it.$$,
 $$Outer query: SELECT d.name, ROUND(AVG(m.value)::numeric, 1) FROM (3 tables joined) WHERE (Temperatur, outdoor, -35 to 45) GROUP BY d.name HAVING AVG(m.value) > ( ... ); The subquery is your task 1 query with AVG(m2.value) instead of MIN and MAX. Use the unrounded AVG in HAVING.$$,
 ARRAY['Subquery', 'HAVING', 'AVG', 'GROUP BY'],
 'A list of outdoor stations whose average temperature is above the network average. Roughly half of all stations should be in it - why?',
 $$SELECT d.name, ROUND(AVG(m.value)::numeric, 1) AS avg_temp FROM measurement m JOIN sensor s ON m.sensor_id = s.id JOIN device d ON s.device_id = d.id WHERE s.title = 'Temperatur' AND d.exposure = 'outdoor' AND m.value BETWEEN -35 AND 45 GROUP BY d.name HAVING AVG(m.value) > (SELECT AVG(m2.value) FROM measurement m2 JOIN sensor s2 ON m2.sensor_id = s2.id JOIN device d2 ON s2.device_id = d2.id WHERE s2.title = 'Temperatur' AND d2.exposure = 'outdoor' AND m2.value BETWEEN -35 AND 45);$$,
 30),

('School Radio Weather Report', 4, 'The Big City Showdown',
 $$The grand finale: which city is warmest right now? Use <code>CASE</code> to give every outdoor temperature measurement a city label based on its device's coordinates:<ul><li><strong>'Münster'</strong>: latitude 51.90–52.00, longitude 7.55–7.70</li><li><strong>'Berlin'</strong>: latitude 52.40–52.65, longitude 13.15–13.65</li><li><strong>'Hamburg'</strong>: latitude 53.45–53.70, longitude 9.75–10.30</li><li><strong>'München'</strong>: latitude 48.05–48.25, longitude 11.40–11.75</li><li><strong>'other'</strong> for everything else</li></ul>Then group by this label and show three columns: the <code>city</code>, the <strong>number of different stations</strong> and the average temperature rounded to 1 decimal. Use the same filters as before (Temperatur, outdoor, −35 to 45).<br><br><i class="bi bi-info-circle text-primary"></i> <strong>Tip:</strong> In PostgreSQL you can group by the name you gave a CASE column: <code>SELECT CASE ... END AS city, ... GROUP BY city</code>. <code>COUNT(DISTINCT d.id)</code> counts each station only once, even if it sent many measurements.$$,
 $$SELECT CASE WHEN d.latitude BETWEEN 51.90 AND 52.00 AND d.longitude BETWEEN 7.55 AND 7.70 THEN 'Münster' WHEN ... THEN 'Berlin' WHEN ... THEN 'Hamburg' WHEN ... THEN 'München' ELSE 'other' END AS city, COUNT(DISTINCT d.id), ROUND(AVG(m.value)::numeric, 1) FROM (3 tables joined) WHERE (Temperatur, outdoor, -35 to 45) GROUP BY city; Spell the city names exactly as in the task (with ü).$$,
 ARRAY['CASE', 'GROUP BY', 'COUNT DISTINCT', 'AVG'],
 'Five rows (Münster, Berlin, Hamburg, München, other) with the number of stations and the average temperature. Which city wins?',
 $$SELECT CASE WHEN d.latitude BETWEEN 51.90 AND 52.00 AND d.longitude BETWEEN 7.55 AND 7.70 THEN 'Münster' WHEN d.latitude BETWEEN 52.40 AND 52.65 AND d.longitude BETWEEN 13.15 AND 13.65 THEN 'Berlin' WHEN d.latitude BETWEEN 53.45 AND 53.70 AND d.longitude BETWEEN 9.75 AND 10.30 THEN 'Hamburg' WHEN d.latitude BETWEEN 48.05 AND 48.25 AND d.longitude BETWEEN 11.40 AND 11.75 THEN 'München' ELSE 'other' END AS city, COUNT(DISTINCT d.id) AS stations, ROUND(AVG(m.value)::numeric, 1) AS avg_temp FROM measurement m JOIN sensor s ON m.sensor_id = s.id JOIN device d ON s.device_id = d.id WHERE s.title = 'Temperatur' AND d.exposure = 'outdoor' AND m.value BETWEEN -35 AND 45 GROUP BY city;$$,
 35)

) AS v(scenario_title, task_order, title, description, hint, sql_concepts, expected, solution, points)
JOIN scenario sc ON sc.title = v.scenario_title
WHERE NOT EXISTS (
  SELECT 1 FROM task t WHERE t.scenario_id = sc.id AND t.task_order = v.task_order
);

COMMIT;

-- ===================== Part 2: fixes to the original tasks =====================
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
