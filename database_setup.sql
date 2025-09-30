--MySQL database setup for MoMo SMS processing system

-- 1) Create database
CREATE DATABASE IF NOT EXISTS momo_sms_db
  CHARACTER SET utf8mb4
  COLLATE utf8mb4_unicode_ci;
USE momo_sms_db;

-- 2) Users / Customers table
CREATE TABLE IF NOT EXISTS users (
  user_id INT AUTO_INCREMENT PRIMARY KEY COMMENT 'PK: unique user id',
  phone_number VARCHAR(20) NOT NULL UNIQUE COMMENT 'E.164 phone number',
  first_name VARCHAR(100) COMMENT 'given name',
  last_name VARCHAR(100) COMMENT 'family name',
  email VARCHAR(255) DEFAULT NULL COMMENT 'optional email',
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT 'record creation time',
  updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT 'last update'
) ENGINE=InnoDB;

-- 3) Transaction_Categories table
CREATE TABLE IF NOT EXISTS categories (
  category_id INT AUTO_INCREMENT PRIMARY KEY COMMENT 'PK: category id',
  code VARCHAR(50) NOT NULL UNIQUE COMMENT 'short code e.g. PAYMENT, TRANSFER, AIRTIME',
  name VARCHAR(150) NOT NULL COMMENT 'human readable category name',
  description TEXT COMMENT 'optional description',
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP
) ENGINE=InnoDB;

-- 4) Transactions table 
CREATE TABLE IF NOT EXISTS transactions (
  transaction_id BIGINT AUTO_INCREMENT PRIMARY KEY COMMENT 'PK: internal transaction id',
  external_id VARCHAR(128) NOT NULL UNIQUE COMMENT 'id from source XML if present',
  sender_id INT NOT NULL COMMENT 'FK -> users.user_id (sender)',
  receiver_id INT DEFAULT NULL COMMENT 'FK -> users.user_id (receiver)',
  amount DECIMAL(13,2) NOT NULL COMMENT 'transaction amount in local currency',
  currency CHAR(3) NOT NULL DEFAULT 'RWF' COMMENT 'ISO currency code',
  transaction_type VARCHAR(50) NOT NULL COMMENT 'raw type from XML',
  status VARCHAR(50) NOT NULL DEFAULT 'PENDING' COMMENT 'e.g., PENDING, SUCCESS, FAILED',
  timestamp DATETIME NOT NULL COMMENT 'time the transaction occurred',
  raw_payload JSON COMMENT 'raw XML converted to JSON for traceability',
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  CONSTRAINT chk_amount CHECK (amount >= 0)
) ENGINE=InnoDB;

-- 5) Junction table: transactions <-> categories (resolves M:N)
CREATE TABLE IF NOT EXISTS transaction_categories (
  tx_cat_id INT AUTO_INCREMENT PRIMARY KEY,
  transaction_id BIGINT NOT NULL,
  category_id INT NOT NULL,
  assigned_by VARCHAR(100) DEFAULT 'system' COMMENT 'who assigned the category',
  assigned_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT fk_txcat_tx FOREIGN KEY (transaction_id) REFERENCES transactions(transaction_id) ON DELETE CASCADE,
  CONSTRAINT fk_txcat_cat FOREIGN KEY (category_id) REFERENCES categories(category_id) ON DELETE RESTRICT,
  UNIQUE KEY ux_tx_cat (transaction_id, category_id)
) ENGINE=InnoDB;

-- 6) System Logs table
CREATE TABLE IF NOT EXISTS system_logs (
  log_id BIGINT AUTO_INCREMENT PRIMARY KEY,
  source VARCHAR(100) NOT NULL COMMENT 'process or module name (etl.parse_xml, etl.clean_normalize...)',
  level ENUM('DEBUG','INFO','WARN','ERROR') NOT NULL DEFAULT 'INFO',
  message TEXT NOT NULL,
  context JSON DEFAULT NULL COMMENT 'optional structured context',
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP
) ENGINE=InnoDB;


CREATE TABLE IF NOT EXISTS processed_files (
  file_id INT AUTO_INCREMENT PRIMARY KEY,
  filename VARCHAR(255) NOT NULL UNIQUE,
  checksum VARCHAR(128) DEFAULT NULL,
  rows_processed INT DEFAULT 0,
  status ENUM('PENDING','PROCESSED','FAILED') NOT NULL DEFAULT 'PENDING',
  processed_at DATETIME DEFAULT NULL,
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP
) ENGINE=InnoDB;

-- 8) Indexes for performance
CREATE INDEX idx_transactions_timestamp ON transactions(timestamp);
CREATE INDEX idx_transactions_sender ON transactions(sender_id);
CREATE INDEX idx_transactions_receiver ON transactions(receiver_id);
CREATE INDEX idx_syslogs_source_created ON system_logs(source, created_at);

-- 9) Foreign keys for transactions (after users table exists)
ALTER TABLE transactions
  ADD CONSTRAINT fk_transactions_sender FOREIGN KEY (sender_id) REFERENCES users(user_id) ON DELETE RESTRICT,
  ADD CONSTRAINT fk_transactions_receiver FOREIGN KEY (receiver_id) REFERENCES users(user_id) ON DELETE SET NULL;

-- 10) Sample DML: insert test data (>=5 records per main table

INSERT INTO users (phone_number, first_name, last_name, email) VALUES
('+250788000001','Jean','Kamanzi','jean.k@example.com'),
('+250788000002','Amina','Uwimana','amina.u@example.com'),
('+250788000003','Eric','Bizimana','eric.b@example.com'),
('+250788000004','Grace','Mukamana','grace.m@example.com'),
('+250788000005','Kayisire','Unknown','kayisire@example.com');

-- Categories (5)
INSERT INTO categories (code, name, description) VALUES
('PAYMENT','Merchant Payment','Payments to merchants'),
('TRANSFER','P2P Transfer','Peer-to-peer transfer'),
('AIRTIME','Airtime Purchase','Buying phone credit'),
('BILL','Bill Payment','Utility or service bill payments'),
('FEE','Service Fee','Transaction fees and commissions');

-- Transactions (6)
INSERT INTO transactions (external_id, sender_id, receiver_id, amount, currency, transaction_type, status, timestamp, raw_payload) VALUES
('ext-0001',1,2,12000.00,'RWF','TRANSFER','SUCCESS','2025-09-15 09:12:00', JSON_OBJECT('raw','<xml>...</xml>')),
('ext-0002',2,3,5000.00,'RWF','PAYMENT','SUCCESS','2025-09-15 10:00:00', JSON_OBJECT('raw','<xml>...</xml>')),
('ext-0003',3,4,2500.50,'RWF','AIRTIME','SUCCESS','2025-09-16 14:22:00', JSON_OBJECT('raw','<xml>...</xml>')),
('ext-0004',4,NULL,10000.00,'RWF','BILL','PENDING','2025-09-17 08:00:00', JSON_OBJECT('raw','<xml>...</xml>')),
('ext-0005',5,1,750.00,'RWF','FEE','SUCCESS','2025-09-17 12:35:00', JSON_OBJECT('raw','<xml>...</xml>')),
('ext-0006',1,5,20000.00,'RWF','TRANSFER','FAILED','2025-09-18 16:01:00', JSON_OBJECT('raw','<xml>...</xml>'));

-- Transaction <-> Category assignments
INSERT INTO transaction_categories (transaction_id, category_id, assigned_by) VALUES
(1,2,'auto-etl'),
(2,1,'auto-etl'),
(3,3,'auto-etl'),
(4,4,'manual-review'),
(5,5,'auto-etl'),
(6,2,'auto-etl');

-- System logs (5)
INSERT INTO system_logs (source, level, message, context) VALUES
('etl.parse_xml','INFO','Parsed momo.xml with 6 transactions', JSON_OBJECT('file','momo.xml','rows',6)),
('etl.clean_normalize','INFO','Normalized phone numbers','{"normalized":true}'),
('etl.categorize','WARN','Could not classify transaction ext-0004','{"external_id":"ext-0004"}'),
('etl.load_db','ERROR','DB constraint violation on insert','{"tx":"ext-0006"}'),
('api.app','INFO','Started API service on port 8000', NULL);

-- Processed files (1)
INSERT INTO processed_files (filename, checksum, rows_processed, status, processed_at) VALUES
('momo.xml','abc123checksum',6,'PROCESSED','2025-09-18 18:00:00');

-- 11) Sample CRUD queries (for documentation / testing)

-- Read: get a full transaction with sender/receiver
SELECT t.transaction_id, t.external_id, t.amount, t.currency, t.status, t.timestamp,
       s.phone_number AS sender_phone, CONCAT(s.first_name,' ',s.last_name) AS sender_name,
       r.phone_number AS receiver_phone, CONCAT(r.first_name,' ',r.last_name) AS receiver_name
FROM transactions t
LEFT JOIN users s ON t.sender_id = s.user_id
LEFT JOIN users r ON t.receiver_id = r.user_id
WHERE t.external_id = 'ext-0001';

+----------------+-------------+----------+----------+---------+---------------------+---------------+--------------+----------------+---------------+
| transaction_id | external_id | amount   | currency | status  | timestamp           | sender_phone  | sender_name  | receiver_phone | receiver_name |
+----------------+-------------+----------+----------+---------+---------------------+---------------+--------------+----------------+---------------+
|              1 | ext-0001    | 12000.00 | RWF      | SUCCESS | 2025-09-15 09:12:00 | +250788000001 | Jean Kamanzi | +250788000002  | Amina Uwimana |
+----------------+-------------+----------+----------+---------+---------------------+---------------+--------------+----------------+---------------+
1 row in set (0.001 sec)


-- Read: transactions with categories (aggregate)
SELECT t.transaction_id, t.external_id, t.amount, GROUP_CONCAT(c.code) AS categories
FROM transactions t
LEFT JOIN transaction_categories tc ON t.transaction_id = tc.transaction_id
LEFT JOIN categories c ON tc.category_id = c.category_id
GROUP BY t.transaction_id;

+----------------+-------------+----------+------------+
| transaction_id | external_id | amount   | categories |
+----------------+-------------+----------+------------+
|              1 | ext-0001    | 12000.00 | TRANSFER   |
|              2 | ext-0002    |  5000.00 | PAYMENT    |
|              3 | ext-0003    |  2500.50 | AIRTIME    |
|              4 | ext-0004    | 10000.00 | BILL       |
|              5 | ext-0005    |   750.00 | FEE        |
|              6 | ext-0006    | 20000.00 | TRANSFER   |
+----------------+-------------+----------+------------+
6 rows in set (0.000 sec)

-- Update: mark transaction as SUCCESS
UPDATE transactions SET status='SUCCESS' WHERE external_id='ext-0004';
mysql> select * from transactions;
+----------------+-------------+-----------+-------------+----------+----------+------------------+---------+---------------------+---------------------------+---------------------+---------------------+
| transaction_id | external_id | sender_id | receiver_id | amount   | currency | transaction_type | status  | timestamp           | raw_payload               | created_at          | updated_at          |
+----------------+-------------+-----------+-------------+----------+----------+------------------+---------+---------------------+---------------------------+---------------------+---------------------+
|              1 | ext-0001    |         1 |           2 | 12000.00 | RWF      | TRANSFER         | SUCCESS | 2025-09-15 09:12:00 | {"raw": "<xml>...</xml>"} | 2025-09-19 14:33:44 | 2025-09-19 14:33:44 |
|              2 | ext-0002    |         2 |           3 |  5000.00 | RWF      | PAYMENT          | SUCCESS | 2025-09-15 10:00:00 | {"raw": "<xml>...</xml>"} | 2025-09-19 14:33:44 | 2025-09-19 14:33:44 |
|              3 | ext-0003    |         3 |           4 |  2500.50 | RWF      | AIRTIME          | SUCCESS | 2025-09-16 14:22:00 | {"raw": "<xml>...</xml>"} | 2025-09-19 14:33:44 | 2025-09-19 14:33:44 |
|              4 | ext-0004    |         4 |        NULL | 10000.00 | RWF      | BILL             | SUCCESS | 2025-09-17 08:00:00 | {"raw": "<xml>...</xml>"} | 2025-09-19 14:33:44 | 2025-09-19 14:35:43 |
|              5 | ext-0005    |         5 |           1 |   750.00 | RWF      | FEE              | SUCCESS | 2025-09-17 12:35:00 | {"raw": "<xml>...</xml>"} | 2025-09-19 14:33:44 | 2025-09-19 14:33:44 |
|              6 | ext-0006    |         1 |           5 | 20000.00 | RWF      | TRANSFER         | FAILED  | 2025-09-18 16:01:00 | {"raw": "<xml>...</xml>"} | 2025-09-19 14:33:44 | 2025-09-19 14:33:44 |
+----------------+-----------

mysql> select * from transactions;
+----------------+-------------+-----------+-------------+----------+----------+------------------+---------+---------------------+---------------------------+---------------------+---------------------+
| transaction_id | external_id | sender_id | receiver_id | amount   | currency | transaction_type | status  | timestamp           | raw_payload               | created_at          | updated_at          |
+----------------+-------------+-----------+-------------+----------+----------+------------------+---------+---------------------+---------------------------+---------------------+---------------------+
|              1 | ext-0001    |         1 |           2 | 12000.00 | RWF      | TRANSFER         | SUCCESS | 2025-09-15 09:12:00 | {"raw": "<xml>...</xml>"} | 2025-09-19 14:33:44 | 2025-09-19 14:33:44 |
|              2 | ext-0002    |         2 |           3 |  5000.00 | RWF      | PAYMENT          | SUCCESS | 2025-09-15 10:00:00 | {"raw": "<xml>...</xml>"} | 2025-09-19 14:33:44 | 2025-09-19 14:33:44 |
|              3 | ext-0003    |         3 |           4 |  2500.50 | RWF      | AIRTIME          | SUCCESS | 2025-09-16 14:22:00 | {"raw": "<xml>...</xml>"} | 2025-09-19 14:33:44 | 2025-09-19 14:33:44 |
|              4 | ext-0004    |         4 |        NULL | 10000.00 | RWF      | BILL             | FAILED  | 2025-09-17 08:00:00 | {"raw": "<xml>...</xml>"} | 2025-09-19 14:33:44 | 2025-09-19 14:37:27 |
|              5 | ext-0005    |         5 |           1 |   750.00 | RWF      | FEE              | SUCCESS | 2025-09-17 12:35:00 | {"raw": "<xml>...</xml>"} | 2025-09-19 14:33:44 | 2025-09-19 14:33:44 |
|              6 | ext-0006    |         1 |           5 | 20000.00 | RWF      | TRANSFER         | FAILED  | 2025-09-18 16:01:00 | {"raw": "<xml>...</xml>"} | 2025-09-19 14:33:44 | 2025-09-19 14:33:44 |
+----------------+-------------+-----------+-------------+----------+----------+------------------+---------+---------------------+---------------------------+---------------------+---------------------+
6 rows in set (0.000 sec)


-- Delete: remove a processed file record (example)
DELETE FROM processed_files WHERE filename='deprecated_file.xml';

mysql> select * from processed_files;
+---------+------------------------+----------------+----------------+-----------+---------------------+---------------------+
| file_id | filename               | checksum       | rows_processed | status    | processed_at        | created_at          |
+---------+------------------------+----------------+----------------+-----------+---------------------+---------------------+
|       1 | momo.xml               | abc123checksum |              6 | PROCESSED | 2025-09-18 18:00:00 | 2025-09-19 14:34:28 |
|       2 | deprecated_file.xml.xm | checksum       |              6 | PROCESSED | 2025-09-18 18:00:00 | 2025-09-19 14:40:51 |
+---------+------------------------+----------------+----------------+-----------+---------------------+---------------------+
2 rows in set (0.000 sec)

mysql> select * from processed_files;
+---------+----------+----------------+----------------+-----------+---------------------+---------------------+
| file_id | filename | checksum       | rows_processed | status    | processed_at        | created_at          |
+---------+----------+----------------+----------------+-----------+---------------------+---------------------+
|       1 | momo.xml | abc123checksum |              6 | PROCESSED | 2025-09-18 18:00:00 | 2025-09-19 14:34:28 |
+---------+----------+----------------+----------------+-----------+---------------------+---------------------+
1 row in set (0.000 sec)
