DROP DATABASE IF EXISTS retail_analytics;
CREATE DATABASE retail_analytics ;
USE retail_analytics;

SET SESSION sql_mode = REPLACE(@@SESSION.sql_mode, 'ONLY_FULL_GROUP_BY', '');
SET @date_from := '2015-06-01';
SET @date_to   := '2016-06-01';
SET @months_total := TIMESTAMPDIFF(MONTH, @date_from, @date_to);

DROP TABLE IF EXISTS customers;
CREATE TABLE customers (
  id_client               INT PRIMARY KEY,
  total_amount            DECIMAL(14,2) NULL,
  gender                  VARCHAR(10)   NULL,
  age                     INT           NULL,
  count_city              INT           NULL,
  response_communcation   TINYINT       NULL,
  communication_3month    TINYINT       NULL,
  tenure                  INT           NULL
) ENGINE=InnoDB;

DROP TABLE IF EXISTS transactions;
CREATE TABLE transactions (
  date_new        DATE          NULL,
  id_check        BIGINT        NULL,
  id_client       INT           NULL,
  count_products  DECIMAL(12,3) NULL,
  sum_payment     DECIMAL(14,2) NULL,
  KEY idx_dt (date_new),
  KEY idx_client (id_client),
  KEY idx_check (id_check),
  KEY idx_client_dt (id_client, date_new)
) ENGINE=InnoDB;

TRUNCATE TABLE customers;
LOAD DATA INFILE 'C:/Users/1/Downloads/customer_info.csv'
INTO TABLE customers
FIELDS TERMINATED BY ',' ENCLOSED BY '"'
LINES TERMINATED BY '\n'
IGNORE 1 LINES
(@Id_client,@Total_amount,@Gender,@Age,@Count_city,@Response_communcation,@Communication_3month,@Tenure)
SET
  id_client = CAST(NULLIF(TRIM(REPLACE(@Id_client, '\r','')),'') AS UNSIGNED),
  total_amount = CASE WHEN TRIM(REPLACE(@Total_amount, '\r',''))='' THEN NULL
                      ELSE CAST(REPLACE(TRIM(REPLACE(@Total_amount, '\r','')),',','.') AS DECIMAL(14,2)) END,
  gender = NULLIF(TRIM(REPLACE(@Gender, '\r','')),''),
  age = CASE WHEN TRIM(REPLACE(@Age, '\r',''))='' THEN NULL ELSE CAST(TRIM(REPLACE(@Age, '\r','')) AS SIGNED) END,
  count_city = CASE WHEN TRIM(REPLACE(@Count_city, '\r',''))='' THEN NULL ELSE CAST(TRIM(REPLACE(@Count_city, '\r','')) AS SIGNED) END,
  response_communcation = CASE WHEN TRIM(REPLACE(@Response_communcation, '\r',''))='' THEN NULL ELSE CAST(TRIM(REPLACE(@Response_communcation, '\r','')) AS SIGNED) END,
  communication_3month = CASE WHEN TRIM(REPLACE(@Communication_3month, '\r',''))='' THEN NULL ELSE CAST(TRIM(REPLACE(@Communication_3month, '\r','')) AS SIGNED) END,
  tenure = CASE WHEN TRIM(REPLACE(@Tenure, '\r',''))='' THEN NULL ELSE CAST(TRIM(REPLACE(@Tenure, '\r','')) AS SIGNED) END;

TRUNCATE TABLE transactions;
LOAD DATA INFILE 'C:/Users/1/Downloads/transactions_info.csv'
INTO TABLE transactions
FIELDS TERMINATED BY ',' ENCLOSED BY '"'
LINES TERMINATED BY '\n'
IGNORE 1 LINES
(@date_str,@Id_check,@ID_client,@Count_products,@Sum_payment)
SET
  date_new = COALESCE(
              STR_TO_DATE(TRIM(REPLACE(@date_str, '\r','')),'%d/%m/%Y'),
              STR_TO_DATE(TRIM(REPLACE(@date_str, '\r','')),'%Y-%m-%d')
            ),
  id_check = CASE WHEN TRIM(REPLACE(@Id_check, '\r',''))='' THEN NULL ELSE CAST(TRIM(REPLACE(@Id_check, '\r','')) AS UNSIGNED) END,
  id_client = CASE WHEN TRIM(REPLACE(@ID_client, '\r',''))='' THEN NULL ELSE CAST(TRIM(REPLACE(@ID_client, '\r','')) AS UNSIGNED) END,
  count_products = CASE WHEN TRIM(REPLACE(@Count_products, '\r',''))='' THEN NULL
                        ELSE CAST(REPLACE(TRIM(REPLACE(@Count_products, '\r','')),',','.') AS DECIMAL(12,3)) END,
  sum_payment = CASE WHEN TRIM(REPLACE(@Sum_payment, '\r',''))='' THEN NULL
                     ELSE CAST(REPLACE(TRIM(REPLACE(@Sum_payment, '\r','')),',','.') AS DECIMAL(14,2)) END;

DROP VIEW IF EXISTS v_checks;
CREATE VIEW v_checks AS
SELECT
  t.id_client,
  t.id_check,
  MIN(t.date_new) AS date_new,
  SUM(t.sum_payment)    AS check_amount,
  SUM(t.count_products) AS products_cnt
FROM transactions t
WHERE t.id_client IS NOT NULL AND t.id_check IS NOT NULL AND t.date_new IS NOT NULL
GROUP BY t.id_client, t.id_check;

SELECT '0)(список клиентов с непрерывной историей за год + средний чек за период + средняя сумма покупок за месяц + количество операций)' AS task;
SELECT
  c.id_client,
  c.gender,
  c.age,
  a.total_spend,
  a.operations_cnt,
  ROUND(a.total_spend / NULLIF(a.operations_cnt,0), 2) AS avg_check_period,
  ROUND(a.total_spend / NULLIF(@months_total,0), 2)     AS avg_spend_per_month
FROM (
  SELECT
    vc.id_client,
    SUM(vc.check_amount) AS total_spend,
    COUNT(*)             AS operations_cnt,
    COUNT(DISTINCT DATE_FORMAT(vc.date_new,'%Y-%m')) AS months_cnt
  FROM v_checks vc
  WHERE vc.date_new >= @date_from AND vc.date_new < @date_to
  GROUP BY vc.id_client
) a
JOIN customers c ON c.id_client = a.id_client
WHERE a.months_cnt = @months_total
ORDER BY a.total_spend DESC;

SELECT '1)(средняя сумма чека в месяц)' AS task;
SELECT
  STR_TO_DATE(DATE_FORMAT(vc.date_new,'%Y-%m-01'),'%Y-%m-%d') AS month_start,
  ROUND(SUM(vc.check_amount) / NULLIF(COUNT(*),0), 2)         AS avg_check_month
FROM v_checks vc
WHERE vc.date_new >= @date_from AND vc.date_new < @date_to
GROUP BY STR_TO_DATE(DATE_FORMAT(vc.date_new,'%Y-%m-01'),'%Y-%m-%d')
ORDER BY month_start;

SELECT '2)(среднее количество операций в месяц)' AS task;
SELECT
  m.month_start,
  ROUND(m.operations_month / NULLIF(m.active_clients_month,0), 3) AS avg_ops_per_active_client_month
FROM (
  SELECT
    STR_TO_DATE(DATE_FORMAT(vc.date_new,'%Y-%m-01'),'%Y-%m-%d') AS month_start,
    COUNT(*)                                                    AS operations_month,
    COUNT(DISTINCT vc.id_client)                                AS active_clients_month
  FROM v_checks vc
  WHERE vc.date_new >= @date_from AND vc.date_new < @date_to
  GROUP BY STR_TO_DATE(DATE_FORMAT(vc.date_new,'%Y-%m-01'),'%Y-%m-%d')
) m
ORDER BY m.month_start;

SELECT '3)(среднее количество клиентов, которые совершали операции, в разрезе месяцев)' AS task;
SELECT
  STR_TO_DATE(DATE_FORMAT(vc.date_new,'%Y-%m-01'),'%Y-%m-%d') AS month_start,
  COUNT(DISTINCT vc.id_client)                                AS active_clients_month
FROM v_checks vc
WHERE vc.date_new >= @date_from AND vc.date_new < @date_to
GROUP BY STR_TO_DATE(DATE_FORMAT(vc.date_new,'%Y-%m-01'),'%Y-%m-%d')
ORDER BY month_start;

SELECT '4)(доля от общего количества операций за год по месяцам)' AS task;
SELECT
  m.month_start,
  m.operations_month,
  ROUND(m.operations_month / NULLIF(t.tot_ops,0), 6) AS share_ops_of_year
FROM (
  SELECT
    STR_TO_DATE(DATE_FORMAT(vc.date_new,'%Y-%m-01'),'%Y-%m-%d') AS month_start,
    COUNT(*)                                                    AS operations_month
  FROM v_checks vc
  WHERE vc.date_new >= @date_from AND vc.date_new < @date_to
  GROUP BY STR_TO_DATE(DATE_FORMAT(vc.date_new,'%Y-%m-01'),'%Y-%m-%d')
) m
CROSS JOIN (
  SELECT COUNT(*) AS tot_ops
  FROM v_checks
  WHERE date_new >= @date_from AND date_new < @date_to
) t
ORDER BY m.month_start;

SELECT '5)(доля суммы операций в месяц от общей суммы за год)' AS task;
SELECT
  m.month_start,
  m.sum_month,
  ROUND(m.sum_month / NULLIF(t.tot_sum,0), 6) AS share_sum_of_year
FROM (
  SELECT
    STR_TO_DATE(DATE_FORMAT(vc.date_new,'%Y-%m-01'),'%Y-%m-%d') AS month_start,
    SUM(vc.check_amount)                                        AS sum_month
  FROM v_checks vc
  WHERE vc.date_new >= @date_from AND vc.date_new < @date_to
  GROUP BY STR_TO_DATE(DATE_FORMAT(vc.date_new,'%Y-%m-01'),'%Y-%m-%d')
) m
CROSS JOIN (
  SELECT SUM(check_amount) AS tot_sum
  FROM v_checks
  WHERE date_new >= @date_from AND date_new < @date_to
) t
ORDER BY m.month_start;

SELECT '6)(% соотношение M/F/NA в каждом месяце + доля затрат)' AS task;
SELECT
  g.month_start,
  g.gender_norm,
  g.clients_gender,
  ROUND(g.clients_gender / NULLIF(mt.clients_total,0) * 100, 2) AS pct_clients,
  ROUND(g.sum_gender / NULLIF(mt.sum_total,0) * 100, 2)         AS pct_spend
FROM (
  SELECT
    STR_TO_DATE(DATE_FORMAT(vc.date_new,'%Y-%m-01'),'%Y-%m-%d') AS month_start,
    CASE WHEN UPPER(TRIM(c.gender)) IN ('M','F') THEN UPPER(TRIM(c.gender)) ELSE 'NA' END AS gender_norm,
    COUNT(DISTINCT vc.id_client) AS clients_gender,
    SUM(vc.check_amount)         AS sum_gender
  FROM v_checks vc
  LEFT JOIN customers c ON c.id_client = vc.id_client
  WHERE vc.date_new >= @date_from AND vc.date_new < @date_to
  GROUP BY
    STR_TO_DATE(DATE_FORMAT(vc.date_new,'%Y-%m-01'),'%Y-%m-%d'),
    CASE WHEN UPPER(TRIM(c.gender)) IN ('M','F') THEN UPPER(TRIM(c.gender)) ELSE 'NA' END
) g
JOIN (
  SELECT
    STR_TO_DATE(DATE_FORMAT(date_new,'%Y-%m-01'),'%Y-%m-%d') AS month_start,
    COUNT(DISTINCT id_client) AS clients_total,
    SUM(check_amount)         AS sum_total
  FROM v_checks
  WHERE date_new >= @date_from AND date_new < @date_to
  GROUP BY STR_TO_DATE(DATE_FORMAT(date_new,'%Y-%m-01'),'%Y-%m-%d')
) mt ON mt.month_start = g.month_start
ORDER BY g.month_start, g.gender_norm;

SELECT '7)(возрастные группы (шаг 10 лет) + Unknown: сумма и количество операций за весь период + средние и %)' AS task;
SELECT
  a.age_group,
  a.sum_amt,
  a.operations_cnt,
  ROUND(a.sum_amt / NULLIF(a.operations_cnt,0), 2) AS avg_check,
  ROUND(a.operations_cnt / NULLIF(t.tot_ops,0) * 100, 2) AS pct_ops_total,
  ROUND(a.sum_amt / NULLIF(t.tot_sum,0) * 100, 2)        AS pct_sum_total
FROM (
  SELECT
    CASE
      WHEN c.age IS NULL OR c.age < 0 THEN 'Unknown'
      ELSE CONCAT(FLOOR(c.age/10)*10, '-', FLOOR(c.age/10)*10 + 9)
    END AS age_group,
    SUM(vc.check_amount) AS sum_amt,
    COUNT(*)             AS operations_cnt
  FROM v_checks vc
  LEFT JOIN customers c ON c.id_client = vc.id_client
  WHERE vc.date_new >= @date_from AND vc.date_new < @date_to
  GROUP BY CASE
      WHEN c.age IS NULL OR c.age < 0 THEN 'Unknown'
      ELSE CONCAT(FLOOR(c.age/10)*10, '-', FLOOR(c.age/10)*10 + 9)
    END
) a
CROSS JOIN (
  SELECT COUNT(*) AS tot_ops, SUM(check_amount) AS tot_sum
  FROM v_checks
  WHERE date_new >= @date_from AND date_new < @date_to
) t
ORDER BY
  CASE WHEN a.age_group='Unknown' THEN 9999 ELSE CAST(SUBSTRING_INDEX(a.age_group,'-',1) AS UNSIGNED) END;

SELECT '8)(возрастные группы поквартально: средние показатели и %)' AS task;
SELECT
  q.quarter_label,
  q.age_group,
  q.sum_amt,
  q.operations_cnt,
  q.active_clients,
  ROUND(q.sum_amt / NULLIF(q.operations_cnt,0), 2)               AS avg_check,
  ROUND(q.operations_cnt / NULLIF(q.active_clients,0), 3)        AS avg_ops_per_client,
  ROUND(q.sum_amt / NULLIF(q.active_clients,0), 2)               AS avg_spend_per_client,
  ROUND(q.operations_cnt / NULLIF(tq.tot_ops_q,0) * 100, 2)      AS pct_ops_in_quarter,
  ROUND(q.sum_amt / NULLIF(tq.tot_sum_q,0) * 100, 2)             AS pct_sum_in_quarter
FROM (
  SELECT
    CONCAT(YEAR(vc.date_new), '-Q', QUARTER(vc.date_new)) AS quarter_label,
    CASE
      WHEN c.age IS NULL OR c.age < 0 THEN 'Unknown'
      ELSE CONCAT(FLOOR(c.age/10)*10, '-', FLOOR(c.age/10)*10 + 9)
    END AS age_group,
    SUM(vc.check_amount)         AS sum_amt,
    COUNT(*)                     AS operations_cnt,
    COUNT(DISTINCT vc.id_client) AS active_clients
  FROM v_checks vc
  LEFT JOIN customers c ON c.id_client = vc.id_client
  WHERE vc.date_new >= @date_from AND vc.date_new < @date_to
  GROUP BY
    CONCAT(YEAR(vc.date_new), '-Q', QUARTER(vc.date_new)),
    CASE
      WHEN c.age IS NULL OR c.age < 0 THEN 'Unknown'
      ELSE CONCAT(FLOOR(c.age/10)*10, '-', FLOOR(c.age/10)*10 + 9)
    END
) q
JOIN (
  SELECT
    CONCAT(YEAR(date_new), '-Q', QUARTER(date_new)) AS quarter_label,
    COUNT(*)          AS tot_ops_q,
    SUM(check_amount) AS tot_sum_q
  FROM v_checks
  WHERE date_new >= @date_from AND date_new < @date_to
  GROUP BY CONCAT(YEAR(date_new), '-Q', QUARTER(date_new))
) tq ON tq.quarter_label = q.quarter_label
ORDER BY
  q.quarter_label,
  CASE WHEN q.age_group='Unknown' THEN 9999 ELSE CAST(SUBSTRING_INDEX(q.age_group,'-',1) AS UNSIGNED) END;
