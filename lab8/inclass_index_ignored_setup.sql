-- ============================================================
-- In-Class Task: Why Is My Index Being Ignored?
-- Laboratory Work 8 - SQL Indexes.  PostgreSQL 12+ (tested on 16).
-- Run this setup first, then work through steps 1-4 on the handout.
-- Steps 3 and 4 change the data; re-run this script to start over.
-- ============================================================

DROP TABLE IF EXISTS shifts, staff;

CREATE TABLE staff (
    staff_id  INT PRIMARY KEY,   full_name VARCHAR(60) NOT NULL,
    dept_id   INT  NOT NULL,     salary    NUMERIC(10,2) NOT NULL,
    hired_on  DATE NOT NULL);

CREATE TABLE shifts (
    shift_id   INT PRIMARY KEY,  staff_id   INT NOT NULL REFERENCES staff(staff_id),
    shift_date DATE NOT NULL,    hours      NUMERIC(4,1) NOT NULL);

INSERT INTO staff
SELECT g, 'Employee ' || g, 1 + g % 12, 40000 + (g * 37) % 60000,
       DATE '2015-01-01' + (g % 3800)
  FROM generate_series(1, 100000) g;

INSERT INTO shifts
SELECT g, 1 + g % 100000, DATE '2024-01-01' + (g % 365), 4 + (g % 9)
  FROM generate_series(1, 400000) g;

CREATE INDEX staff_hired_idx ON staff(hired_on);
VACUUM ANALYZE staff, shifts;
