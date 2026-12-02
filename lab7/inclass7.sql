DROP TABLE IF EXISTS invoices, clients CASCADE;

CREATE TABLE clients (
    client_id    char(2)     PRIMARY KEY,
    client_name  varchar(14) NOT NULL,
    city         varchar(10) NOT NULL,
    credit_limit int         NOT NULL      -- keep this one hidden
);


CREATE TABLE invoices (
    invoice_id char(2) PRIMARY KEY,
    client_id  char(2) REFERENCES clients,
    amount     int  NOT NULL,
    issued     date NOT NULL
);

INSERT INTO clients VALUES
('C1','Astana Tech',   'Astana',   5000000),
('C2','Almaty Foods',  'Almaty',   2500000),
('C3','Shymkent Build','Shymkent', 8000000);

INSERT INTO invoices VALUES
('I1','C1',450000,'2026-01-15'),
('I2','C1',320000,'2026-02-10'),
('I3','C2',180000,'2026-02-20'),
('I4','C3',900000,'2026-03-01');


--Part A
--1
CREATE ROLE auditor;
GRANT SELECT ON ALL TABLES IN SCHEMA public TO auditor;
SET ROLE auditor;

SELECT * FROM clients;
SELECT * FROM invoices;

--2
CREATE TABLE payments (
    pay_id CHAR(2) PRIMARY KEY,
    paid INTEGER NOT NULL
);
INSERT INTO payments VALUES (1, 5000);
SELECT * FROM payments AS auditor;

--3
ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT SELECT ON TABLES TO auditor;
CREATE TABLE new_table(
    order_id CHAR(2) primary key,
    order_name CHAR(50)
);
INSERT INTO new_table VALUES (1, 'Smt');
SELECT * FROM new_table AS auditor;

--4
SELECT * FROM payments AS auditor;


--Part B

--1
CREATE ROLE temp_staff;
GRANT SELECT ON invoices TO public;

SELECT * FROM invoices as temp_staff;

--2
REVOKE SELECT ON invoices FROM temp_staff;

--3
SELECT relname, relacl FROM pg_class
WHERE relname = 'invoices';

--Part C
--1
CREATE ROLE desk_clerk;
GRANT SELECT (client_id, client_name, city) ON clients TO desk_clerk;

--2
