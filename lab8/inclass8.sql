DROP TABLE IF EXISTS shifts, staff;
CREATE TABLE staff (
staff_id INT PRIMARY KEY, full_name VARCHAR(60) NOT NULL,
dept_id INT NOT NULL, salary NUMERIC(10,2) NOT NULL,
hired_on DATE NOT NULL);
CREATE TABLE shifts (
shift_id INT PRIMARY KEY, staff_id INT NOT NULL REFERENCES staff(staff_id),
shift_date DATE NOT NULL, hours NUMERIC(4,1) NOT NULL);
INSERT INTO staff SELECT g, 'Employee ' || g, 1 + g % 12,
40000 + (g * 37) % 60000, DATE '2015-01-01' + (g % 3800)
FROM generate_series(1, 100000) g;
INSERT INTO shifts SELECT g, 1 + g % 100000, DATE '2024-01-01' + (g % 365), 4 + (g % 9)
FROM generate_series(1, 400000) g;
CREATE INDEX staff_hired_idx ON staff(hired_on);
CREATE INDEX staff_dept_idx ON staff(dept_id);
VACUUM ANALYZE staff, shifts;

--1
EXPLAIN (ANALYZE, COSTS OFF) SELECT count(*) FROM staff WHERE EXTRACT(YEAR FROM hired_on) = 2021;

EXPLAIN (ANALYZE, COSTS OFF)
SELECT count(*) FROM staff
WHERE hired_on >= DATE '2021-01-01' AND hired_on < DATE '2022-01-01';

--The first one prints Seq Scan which means it scanned the whole table,
--not by index

--2
EXPLAIN (ANALYZE, COSTS OFF) SELECT sh.shift_id, sh.hours
FROM shifts sh JOIN staff s ON s.staff_id = sh.staff_id
WHERE s.hired_on = DATE '2021-06-15';

CREATE INDEX shifts_staff_idx ON shifts(staff_id);
DROP INDEX shifts_staff_idx;

EXPLAIN (ANALYZE, COSTS OFF) SELECT sh.shift_id, sh.hours
FROM shifts sh JOIN staff s ON s.staff_id = sh.staff_id
WHERE s.hired_on = DATE '2021-06-15';

--Before join method was hash join, after it is now index join.
--Both queries printed 104 rows
--Both tables were being read in full, but in result the common ones came out

--3
UPDATE staff SET dept_id = 99, salary = salary + 1 WHERE staff_id <= 50000;
EXPLAIN ANALYZE SELECT count(*) FROM staff s JOIN shifts sh ON sh.staff_id = s.staff_id
WHERE s.dept_id = 99;
ANALYZE staff;
EXPLAIN ANALYZE SELECT count(*) FROM staff s JOIN shifts sh ON sh.staff_id = s.staff_id
WHERE s.dept_id = 99;

--After ANALYZE nothing has changed

--4
SELECT indexrelname, pg_size_pretty(pg_relation_size(indexrelid)) AS size
FROM pg_stat_user_indexes WHERE relname = 'staff' ORDER BY indexrelname;
REINDEX TABLE staff;
SELECT indexrelname, pg_size_pretty(pg_relation_size(indexrelid)) AS size
FROM pg_stat_user_indexes WHERE relname = 'staff' ORDER BY indexrelname;

--The size of the index in the first query was higher than in the second one.
--It is because REINDEX rebuild an index from scratch.
--first query:

--staff_dept_idx = 1296kb
--staff_hired_idx = 1528kb
--staff_pkey = 3320kb

--after:
--staff_dept_idx = 696kb
--staff_hired_idx = 776kb
--staff_pkey = 2208kb

--It happened because in the previous query we did
--UPDATE staff SET dept_id = 99, salary = salary + 1 WHERE staff_id <= 50000;
--Which made some changes in memory, so that is why it printed extra space.