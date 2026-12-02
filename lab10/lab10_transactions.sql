--Part 3
--3.1
CREATE TABLE accounts (
id SERIAL PRIMARY KEY,
name VARCHAR(100) NOT NULL,
balance DECIMAL(10, 2) DEFAULT 0.00
);

CREATE TABLE products (
id SERIAL PRIMARY KEY,
shop VARCHAR(100) NOT NULL,
product VARCHAR(100) NOT NULL,
price DECIMAL(10, 2) NOT NULL
);

INSERT INTO accounts (name, balance) VALUES
('Alice', 1000.00),
('Bob', 500.00),
('Wally', 750.00);

INSERT INTO products (shop, product, price) VALUES
('Joe''s Shop', 'Coke', 2.50),
('Joe''s Shop', 'Pepsi', 3.00)

--3.2
BEGIN;
UPDATE accounts SET balance = balance - 100.00
    WHERE name = 'Alice';
UPDATE accounts SET balance = balance + 100.00
    WHERE name = 'Bob';
COMMIT;

SELECT * FROM accounts ORDER BY id;
--Alice = 900.00, Bob = 600.00. The total (2250.00) did not change.

--A transfer is one logical operation. In one transaction both UPDATEs
-- are atomic: either both are applied or none, so money is never lost
-- or created.

--After a crash Alice would have 900 but Bob still 500: 100 would
--disappear and the data would be inconsistent. Inside a transaction
--the unfinished work is rolled back during recovery.

--3.3
BEGIN;
UPDATE accounts SET balance = balance - 500.00
WHERE name = 'Alice';
SELECT * FROM accounts WHERE name = 'Alice';
-- Oops! Wrong amount, let's undo
ROLLBACK;
SELECT * FROM accounts WHERE name = 'Alice';

-- a) After the UPDATE (before ROLLBACK): 400.00.
-- b) After ROLLBACK: 900.00 - the change was never made permanent.
-- c) ROLLBACK is used when: a business check fails (not enough money,
--    out of stock, invalid input); an SQL error happens in the middle of a
--    multi-step operation (constraint violation, deadlock, serialization
--    failure); the user cancels the operation or an external service
--    (payment gateway) returns an error; in tests to keep data clean.

--3.4
BEGIN;
UPDATE accounts SET balance = balance - 100.00
WHERE name = 'Alice';
SAVEPOINT my_savepoint;
UPDATE accounts SET balance = balance + 100.00
WHERE name = 'Bob';
-- Oops, should transfer to Wally instead
ROLLBACK TO my_savepoint;
UPDATE accounts SET balance = balance + 100.00
WHERE name = 'Wally';
COMMIT;

-- a) Alice = 800.00, Bob = 600.00, Wally = 850.00.
-- b) Bob was credited only temporarily inside the transaction.
--    ROLLBACK TO my_savepoint undid everything after the savepoint,
--    including Bob's +100, so in the final state Bob is unchanged.
-- c) A savepoint undoes only the wrong part and keeps the work done before
--    it (Alice's debit). A new transaction would throw away everything and
--    the whole operation would have to be repeated. The corrected transfer
--    is still committed as one atomic unit.

--3.5
BEGIN TRANSACTION ISOLATION LEVEL READ COMMITTED;
SELECT * FROM products WHERE shop = 'Joe''s Shop';

SELECT * FROM products WHERE shop = 'Joe''s Shop';
COMMIT;


DELETE FROM products;
INSERT INTO products (shop, product, price) VALUES
    ('Joe''s Shop', 'Coke', 2.50),
    ('Joe''s Shop', 'Pepsi', 3.00);

--B
BEGIN TRANSACTION ISOLATION LEVEL SERIALIZABLE;
SELECT * FROM products WHERE shop = 'Joe''s Shop';


SELECT * FROM products WHERE shop = 'Joe''s Shop';
--  4 | Joe's Shop | Coke  | 2.50      <- still the old data
--  5 | Joe's Shop | Pepsi | 3.00
COMMIT;
SELECT * FROM products WHERE shop = 'Joe''s Shop';

-- a) Scenario A: before T2 commits, T1 sees Coke 2.50 and Pepsi 3.00;
--    after T2 commits the same SELECT inside T1 returns only Fanta 3.50
--    (non-repeatable read + phantom).
-- b) Scenario B: T1 sees Coke and Pepsi both times. Fanta appears only
--    after T1 ends and a new transaction starts.
-- c) READ COMMITTED takes a new snapshot for every statement, so each query
--    sees everything committed before it. SERIALIZABLE uses one snapshot for
--    the whole transaction and also checks that the result equals some
--    serial order; otherwise one transaction is aborted with a
--    serialization error. Here T1 behaves as if it ran entirely before T2.

--3.6
BEGIN TRANSACTION ISOLATION LEVEL REPEATABLE READ;
SELECT MAX(price), MIN(price) FROM products
WHERE shop = 'Joe''s Shop';
-- Wait for Terminal 2
SELECT MAX(price), MIN(price) FROM products
WHERE shop = 'Joe''s Shop';
COMMIT;

-- a) No. Inside the REPEATABLE READ transaction T1 still gets 3.50 / 3.50.
--    By the SQL standard REPEATABLE READ may show phantoms, but PostgreSQL
--    implements it as snapshot isolation, which also hides new rows.
-- b) Phantom read: a transaction runs the same query with a condition twice
--    and the second time gets a different SET of rows, because another
--    committed transaction inserted/deleted rows matching the condition.
-- c) By the SQL standard only SERIALIZABLE. In PostgreSQL both REPEATABLE
--    READ and SERIALIZABLE prevent phantoms.

--3.7
BEGIN TRANSACTION ISOLATION LEVEL READ UNCOMMITTED;
SELECT * FROM products WHERE shop = 'Joe''s Shop';
-- Wait for Terminal 2 to UPDATE but NOT commit
SELECT * FROM products WHERE shop = 'Joe''s Shop';
-- Wait for Terminal 2 to ROLLBACK
SELECT * FROM products WHERE shop = 'Joe''s Shop';
COMMIT;

-- a) In PostgreSQL - no. PostgreSQL accepts READ UNCOMMITTED but runs it
--    exactly like READ COMMITTED, so dirty reads are impossible. In a DBMS
--    that really implements it (SQL Server, MySQL) T1 would see 99.99.
--    That is a problem because the value never officially existed: T2
--    rolled it back, but T1 could already have used it (shown a price,
--    charged a customer, put it in a report).
-- b) Dirty read: reading data written by another transaction that has not
--    committed yet. If it rolls back, the reader used data that never
--    existed.
-- c) READ UNCOMMITTED gives no guarantee that the data is real; decisions
--    may be based on values that are later rolled back. The speed gain is
--    small; acceptable only for rough statistics.

--4

--ex 1
CREATE OR REPLACE PROCEDURE transfer(p_from VARCHAR, p_to VARCHAR, p_amount DECIMAL)
LANGUAGE plpgsql AS $$
DECLARE
    v_balance DECIMAL(10,2);
BEGIN
    IF p_amount <= 0 THEN
        RAISE EXCEPTION 'Transfer amount must be positive, got %', p_amount;
    END IF;

    -- lock the sender row so nobody can change it until we finish
    SELECT balance INTO v_balance FROM accounts WHERE name = p_from FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Account % not found', p_from;
    END IF;

    PERFORM 1 FROM accounts WHERE name = p_to FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Account % not found', p_to;
    END IF;

    IF v_balance < p_amount THEN
        RAISE EXCEPTION 'Insufficient funds: % has %, needs %', p_from, v_balance, p_amount;
    END IF;

    UPDATE accounts SET balance = balance - p_amount WHERE name = p_from;
    UPDATE accounts SET balance = balance + p_amount WHERE name = p_to;
    RAISE NOTICE 'Transferred % from % to %', p_amount, p_from, p_to;
END;
$$;

-- Success (Bob has 600.00)
BEGIN;
CALL transfer('Bob', 'Wally', 200.00);
-- NOTICE:  Transferred 200.00 from Bob to Wally
COMMIT;

SELECT * FROM accounts ORDER BY id;
--   1 | Alice |  800.00
--   2 | Bob   |  400.00
--   3 | Wally | 1050.00

-- Failure (Bob has 400.00, tries to send 1000.00)
BEGIN;
CALL transfer('Bob', 'Wally', 1000.00);
-- ERROR:  Insufficient funds: Bob has 400.00, needs 1000.00
COMMIT;
-- ROLLBACK   <- after an error the transaction is aborted, COMMIT becomes ROLLBACK

SELECT * FROM accounts ORDER BY id;
--   1 | Alice |  800.00
--   2 | Bob   |  400.00      <- unchanged
--   3 | Wally | 1050.00


-- ---------------------------------------------------------------------
-- Exercise 2: transaction with multiple savepoints
-- ---------------------------------------------------------------------
BEGIN;
INSERT INTO products (shop, product, price) VALUES ('Joe''s Shop', 'Juice', 5.00);
SAVEPOINT sp_after_insert;
UPDATE products SET price = 6.50 WHERE product = 'Juice';
SAVEPOINT sp_after_update;
DELETE FROM products WHERE product = 'Juice';
ROLLBACK TO SAVEPOINT sp_after_insert;
COMMIT;

SELECT * FROM products ORDER BY id;
--  id |    shop    | product | price
-- ----+------------+---------+-------
--   6 | Joe's Shop | Fanta   |  3.50
--   7 | Joe's Shop | Sprite  |  4.00
--   8 | Joe's Shop | Juice   |  5.00

-- Final state: Juice exists with its ORIGINAL price 5.00. Rolling back to
-- the first savepoint undid both the UPDATE and the DELETE (and removed
-- sp_after_update). Only the INSERT was committed.


-- ---------------------------------------------------------------------
-- Exercise 3: two users withdraw from the same account at the same time
-- Shared account = 1000. T1 withdraws 300, T2 withdraws 400.
-- Correct result = 300. Balance is reset to 1000 before each case.
--
--  Case | Isolation / technique                      | Final | Result
--  A    | READ COMMITTED, app reads then writes value |  600  | lost update
--  B    | READ COMMITTED + SELECT ... FOR UPDATE      |  300  | correct, T2 waits
--  C    | REPEATABLE READ                            |  700  | T2 aborted -> retry
--  D    | SERIALIZABLE, both withdraw 800            |  200  | overdraft prevented
-- ---------------------------------------------------------------------
INSERT INTO accounts (name, balance) VALUES ('Shared', 1000.00);

-- ---------- Case A: READ COMMITTED, read-modify-write ----------
-- [T1] step 1
BEGIN ISOLATION LEVEL READ COMMITTED;
SELECT balance FROM accounts WHERE name = 'Shared';            -- 1000.00
-- [T2] step 2
BEGIN ISOLATION LEVEL READ COMMITTED;
SELECT balance FROM accounts WHERE name = 'Shared';            -- 1000.00
-- [T1] step 3 (application computed 1000 - 300)
UPDATE accounts SET balance = 700.00 WHERE name = 'Shared';
COMMIT;
-- [T2] step 4 (application computed 1000 - 400)
UPDATE accounts SET balance = 600.00 WHERE name = 'Shared';
COMMIT;

SELECT balance FROM accounts WHERE name = 'Shared';            -- 600.00 (WRONG)
-- Users took 700 in total, but the account lost only 400: T1's update was lost.

UPDATE accounts SET balance = 1000.00 WHERE name = 'Shared';

-- ---------- Case B: READ COMMITTED + row lock ----------
-- [T1] step 1
BEGIN ISOLATION LEVEL READ COMMITTED;
SELECT balance FROM accounts WHERE name = 'Shared' FOR UPDATE; -- 1000.00
-- [T2] step 2
BEGIN ISOLATION LEVEL READ COMMITTED;
SELECT balance FROM accounts WHERE name = 'Shared' FOR UPDATE; -- BLOCKS, waits for T1
-- [T1] step 3
UPDATE accounts SET balance = balance - 300.00 WHERE name = 'Shared';
COMMIT;
-- [T2] step 4 (its SELECT now returns 700.00)
UPDATE accounts SET balance = balance - 400.00 WHERE name = 'Shared';
COMMIT;

SELECT balance FROM accounts WHERE name = 'Shared';            -- 300.00 (correct)

UPDATE accounts SET balance = 1000.00 WHERE name = 'Shared';

-- ---------- Case C: REPEATABLE READ ----------
-- [T1] step 1
BEGIN ISOLATION LEVEL REPEATABLE READ;
SELECT balance FROM accounts WHERE name = 'Shared';            -- 1000.00
-- [T2] step 2
BEGIN ISOLATION LEVEL REPEATABLE READ;
SELECT balance FROM accounts WHERE name = 'Shared';            -- 1000.00
-- [T1] step 3
UPDATE accounts SET balance = balance - 300.00 WHERE name = 'Shared';
COMMIT;
-- [T2] step 4
UPDATE accounts SET balance = balance - 400.00 WHERE name = 'Shared';
-- ERROR:  could not serialize access due to concurrent update
ROLLBACK;

SELECT balance FROM accounts WHERE name = 'Shared';            -- 700.00
-- T2 must be retried by the application; on retry it sees 700 -> result 300.

UPDATE accounts SET balance = 1000.00 WHERE name = 'Shared';

-- ---------- Case D: SERIALIZABLE, overdraft attempt ----------
-- Both users check balance >= 800, then withdraw 800.
-- [T1] step 1
BEGIN ISOLATION LEVEL SERIALIZABLE;
SELECT balance FROM accounts WHERE name = 'Shared';            -- 1000.00
-- [T2] step 2
BEGIN ISOLATION LEVEL SERIALIZABLE;
SELECT balance FROM accounts WHERE name = 'Shared';            -- 1000.00
-- [T1] step 3
UPDATE accounts SET balance = balance - 800.00 WHERE name = 'Shared';
COMMIT;
-- [T2] step 4
UPDATE accounts SET balance = balance - 800.00 WHERE name = 'Shared';
-- ERROR:  could not serialize access due to concurrent update
ROLLBACK;

SELECT balance FROM accounts WHERE name = 'Shared';            -- 200.00
-- Without the abort the balance would be -600. On retry T2 sees 200 and
-- its own check rejects the withdrawal.

-- Conclusion: READ COMMITTED alone does not protect a read-then-write
-- pattern; use FOR UPDATE or an atomic UPDATE ... SET balance = balance - x.
-- REPEATABLE READ and SERIALIZABLE detect the conflict and abort one
-- transaction, so the application must be ready to retry.


-- ---------------------------------------------------------------------
-- Exercise 4: Sally sees MAX < MIN (Sells relation from the lecture)
-- ---------------------------------------------------------------------
CREATE TABLE sells (
    shop VARCHAR(100),
    product VARCHAR(100),
    price DECIMAL(10,2)
);
INSERT INTO sells VALUES ('Joe''s Bar', 'Bud', 2.50), ('Joe''s Bar', 'Miller', 3.00);

-- ---------- A) Problem: no transactions (each statement autocommits) ----------
-- [Sally] (max)
SELECT MAX(price) FROM sells WHERE shop = 'Joe''s Bar';        -- 3.00
-- [Joe] (del)
DELETE FROM sells WHERE shop = 'Joe''s Bar';
-- [Joe] (ins)
INSERT INTO sells VALUES ('Joe''s Bar', 'Heineken', 3.50);
-- [Sally] (min)
SELECT MIN(price) FROM sells WHERE shop = 'Joe''s Bar';        -- 3.50
-- Sally sees MAX = 3.00 < MIN = 3.50 - impossible for any real state of the table:
-- her max came from the old prices and her min from the new ones.

-- reset
DELETE FROM sells;
INSERT INTO sells VALUES ('Joe''s Bar', 'Bud', 2.50), ('Joe''s Bar', 'Miller', 3.00);

-- ---------- B) Fix: both use transactions ----------
-- [Sally] step 1
BEGIN TRANSACTION ISOLATION LEVEL REPEATABLE READ;   -- or SERIALIZABLE
SELECT MAX(price) FROM sells WHERE shop = 'Joe''s Bar';        -- 3.00
-- [Joe] step 2
BEGIN;
DELETE FROM sells WHERE shop = 'Joe''s Bar';
INSERT INTO sells VALUES ('Joe''s Bar', 'Heineken', 3.50);
COMMIT;
-- [Sally] step 3
SELECT MIN(price) FROM sells WHERE shop = 'Joe''s Bar';        -- 2.50
COMMIT;
-- Sally gets MAX = 3.00, MIN = 2.50: a consistent picture of the old state.
-- Joe's DELETE+INSERT is one atomic unit, and Sally's snapshot hides it.
-- After her COMMIT a new query shows the new state:
SELECT MAX(price), MIN(price) FROM sells WHERE shop = 'Joe''s Bar';   -- 3.50 | 3.50


--5
                                                                      /*
1. ACID with examples:
   - Atomicity: a bank transfer debits Alice and credits Bob; if the credit
     fails, the debit is rolled back too (Task 1, Exercise 1).
   - Consistency: constraints hold before and after a transaction, e.g. the
     total money stays the same and a CHECK (balance >= 0) is never broken.
   - Isolation: two cashiers withdrawing from one account do not see each
     other's half-finished work; the result is as if they ran one by one
     (Exercise 3).
   - Durability: after COMMIT of an order the data survives a power failure,
     because it was written to the WAL before COMMIT returned.

2. COMMIT makes all changes of the transaction permanent and visible to
   others. ROLLBACK discards all changes since BEGIN, as if they never
   happened.

3. SAVEPOINT is used when only part of the transaction is wrong and the
   earlier work should be kept: e.g. in a long order import one bad line is
   rolled back to its savepoint and the rest continues (Task 3, Exercise 2).

4. Isolation levels (weakest -> strongest):
   - READ UNCOMMITTED: may see uncommitted data; dirty, non-repeatable and
     phantom reads possible (PostgreSQL treats it as READ COMMITTED).
   - READ COMMITTED: sees only committed data, but each statement takes a
     new snapshot -> non-repeatable reads and phantoms. Default in PostgreSQL.
   - REPEATABLE READ: one snapshot for the whole transaction; rows already
     read do not change; phantoms allowed by the standard (not in PostgreSQL).
   - SERIALIZABLE: result equals some serial execution; no anomalies, but
     transactions may be aborted and must be retried.
   Higher level = more correctness, less concurrency and more retries.

5. Dirty read = reading another transaction's uncommitted changes. Allowed
   only by READ UNCOMMITTED.

6. Non-repeatable read = reading the same row twice in one transaction and
   getting different values because another transaction updated it and
   committed in between. Example: T1 reads Alice's balance 900, T2 updates it
   to 800 and commits, T1 reads again and gets 800 (READ COMMITTED).

7. Phantom read = the same query with a WHERE condition returns a different
   set of rows because another transaction inserted/deleted matching rows
   (Task 5). Prevented by SERIALIZABLE (by the standard); in PostgreSQL also
   by REPEATABLE READ.

8. In a high-traffic application READ COMMITTED has no serialization
   failures and no retries, fewer conflicts and better throughput.
   SERIALIZABLE adds tracking overhead and aborts transactions under
   contention. Most operations are safe with READ COMMITTED plus atomic
   updates or explicit locks (SELECT ... FOR UPDATE) where needed.

9. Transactions group operations into atomic units and isolate them from
   each other, so concurrent users never see half-finished changes and
   cannot overwrite each other's work (lost updates). Locks and snapshots
   keep each transaction's view consistent, and conflicting transactions are
   blocked or aborted instead of corrupting data.

10. Uncommitted changes are lost on a crash. During recovery the DBMS
    replays the WAL: committed transactions are restored (durability) and
    uncommitted ones are rolled back (atomicity), so the database returns
    to the last consistent state.
*/


/*
=====================================================================
ТРИ ПРОБЛЕМЫ ПАРАЛЛЕЛЬНЫХ ТРАНЗАКЦИЙ (АНОМАЛИИ)
Пример: Fanta стоит 3.50
=====================================================================

1. DIRTY READ (грязное чтение)
   Транзакция видит изменения, которые другая ещё НЕ сохранила.

   T2: BEGIN;
   T2: UPDATE цена Fanta = 99.99;     -- ещё не COMMIT
   T1: SELECT цена Fanta;             -- видит 99.99 (!)
   T2: ROLLBACK;                      -- передумал, цена снова 3.50

   T1 увидела цену 99.99, которой никогда не было. Если бы магазин
   в этот момент взял с покупателя 99.99, это была бы реальная ошибка.

2. NON-REPEATABLE READ (неповторяемое чтение)
   Одна и та же строка читается дважды, а между чтениями её кто-то
   изменил и сохранил.

   T1: BEGIN;
   T1: SELECT цена Fanta;             -- 3.50
   T2: UPDATE цена Fanta = 4.00; COMMIT;
   T1: SELECT цена Fanta;             -- 4.00 (!)

   Внутри одной транзакции одна строка дала два разных значения.
   Данные уже сохранены и настоящие, но транзакция видит их
   непоследовательно.

3. PHANTOM READ (фантомное чтение)
   Запрос с условием выполняется дважды, и во второй раз приходит
   другой НАБОР строк: кто-то добавил или удалил строку.

   T1: BEGIN;
   T1: SELECT * WHERE shop = 'Joe';   -- Fanta            (1 строка)
   T2: INSERT Sprite в 'Joe'; COMMIT;
   T1: SELECT * WHERE shop = 'Joe';   -- Fanta, Sprite    (2 строки!)

   Sprite появилась как "призрак". Старые строки не менялись,
   просто добавилась новая.

Разница между 2 и 3:
   - non-repeatable read: ИЗМЕНИЛАСЬ строка, которую уже читали;
   - phantom read: ПОЯВИЛАСЬ или ИСЧЕЗЛА строка под условием запроса.

=====================================================================
ЧЕТЫРЕ УРОВНЯ ИЗОЛЯЦИИ
Каждый следующий уровень защищает от одной проблемы больше.
=====================================================================

   Уровень            | Dirty read | Non-repeatable | Phantom
   -------------------+------------+----------------+------------------
   READ UNCOMMITTED   | возможен   | возможен       | возможен
   READ COMMITTED     | защищён    | возможен       | возможен
   REPEATABLE READ    | защищён    | защищён        | возможен (*)
   SERIALIZABLE       | защищён    | защищён        | защищён

   (*) по стандарту SQL. В PostgreSQL REPEATABLE READ защищает
       и от фантомов.
*/