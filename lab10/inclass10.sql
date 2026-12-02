DROP TABLE IF EXISTS accounts, products;
CREATE TABLE accounts (id SERIAL PRIMARY KEY, name VARCHAR(100) NOT NULL UNIQUE,
balance DECIMAL(10,2) NOT NULL CHECK (balance >= 0));
CREATE TABLE products (id SERIAL PRIMARY KEY, shop VARCHAR(100) NOT NULL,
product VARCHAR(100) NOT NULL, price DECIMAL(10,2) NOT NULL);
INSERT INTO accounts (name, balance) VALUES ('Alice',1000.00), ('Bob',500.00), ('Wally',750.00);
INSERT INTO products (shop, product, price) VALUES
('Joe''s Shop','Coke',2.50), ('Joe''s Shop','Pepsi',3.00), ('Joe''s Shop','Fanta',2.80);

--T1
-- step 1 T1 (Alice pays Bob 100)
BEGIN;
UPDATE accounts SET balance = balance - 100
WHERE name = 'Alice';
-- step 3 T1
UPDATE accounts SET balance = balance + 100
WHERE name = 'Bob';
-- step 6 T1
COMMIT;
SELECT name, balance FROM accounts ORDER BY id;
ROLLBACK;
--At step 3 it waits until T2 executes a transaction, then when I did step 4
--it gave an error:
--ERROR: deadlock detected
--it blocked the transaction
-- the final balance:
-- alice: 900, bob: 600, wally hasn't changed

--2
-- step 1 T1 (price rise: +0.30 on cheap drinks)
BEGIN;
UPDATE products SET price = price + 0.30
WHERE price < 3.00;
-- step 3 T1
COMMIT;

--T2 updates rows which price is low than 3, but only after T1 commits all its
--transactions.
--At step 3, it increases price by 0.3 where price is low than 3, but it
--does not do T2

--After doing step 4, the price is muliplied by 2
--T2 Updates only 1 row, which is Coke
--Final balances are:
--coke: 5.60,pepsi: 3.00,fanta:3.10

--Read committed here checks where condition at T2, after T1 committed the changes
--So it means, it works with values which T1 has updated, not the initials

--3
-- step 1 T1
BEGIN;
UPDATE accounts SET balance = balance + 1
WHERE name = 'Wally';
-- step 5 T1
ROLLBACK;

--step 2 works, but it does not change anything
--step 3 does not work, it gives an error:
--ERROR: could not obtain lock on row in relation "accounts"
--step 4 gives an error as well:
--ERROR: canceling statement due to lock timeout

--Wally's balance is 750, as it was

--short lock_timeout is better when trying to reconnect to the website, we can set
--a timer for a few seconds and wait until it connects again

--NOWAit

--4
-- step 1 T1 (Alice pays Bob 100)
SELECT * from accounts
FOR UPDATE NOWAIT;

BEGIN;
UPDATE accounts SET balance = balance - 100
WHERE name = 'Alice';
-- step 3 T1
UPDATE accounts SET balance = balance + 100
WHERE name = 'Bob';
-- step 6 T1
COMMIT;
SELECT name, balance FROM accounts ORDER BY id;

ROLLBACK




