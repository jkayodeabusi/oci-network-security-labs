-- OCI-SEC.09 seed data: a small HR schema with obviously fake PII for Data Safe discovery.
-- Run as ADMIN in Database Actions > SQL. Every value is synthetic.
CREATE USER agbabullc_hr NO AUTHENTICATION;            -- schema-only account, nobody signs in as it
ALTER USER agbabullc_hr QUOTA 100M ON data;

CREATE TABLE agbabullc_hr.employees (
  employee_id    NUMBER PRIMARY KEY,
  first_name     VARCHAR2(50),
  last_name      VARCHAR2(50),
  email          VARCHAR2(120),
  phone_number   VARCHAR2(30),
  date_of_birth  DATE,
  national_id    VARCHAR2(20),     -- fake UK NI number format
  salary         NUMBER(10,2),
  bank_account   VARCHAR2(34),     -- fake IBAN format
  hire_date      DATE
);

CREATE TABLE agbabullc_hr.payroll_cards (
  employee_id    NUMBER REFERENCES agbabullc_hr.employees(employee_id),
  card_number    VARCHAR2(19),     -- test card numbers only (4111..., 5555...)
  card_expiry    VARCHAR2(5)
);

INSERT INTO agbabullc_hr.employees VALUES (1001,'Ada','Okafor','ada.okafor@example.com','+44 20 7946 0001',DATE '1988-04-12','QQ123456A',72000,'GB00TEST00000000000001',DATE '2019-03-01');
INSERT INTO agbabullc_hr.employees VALUES (1002,'Liam','Chen','liam.chen@example.com','+44 20 7946 0002',DATE '1991-11-03','QQ123456B',65500,'GB00TEST00000000000002',DATE '2020-07-15');
INSERT INTO agbabullc_hr.employees VALUES (1003,'Sofia','Mensah','sofia.mensah@example.com','+44 20 7946 0003',DATE '1985-06-25','QQ123456C',88000,'GB00TEST00000000000003',DATE '2017-01-09');
INSERT INTO agbabullc_hr.employees VALUES (1004,'Noah','Patel','noah.patel@example.com','+44 20 7946 0004',DATE '1994-02-17','QQ123456D',54000,'GB00TEST00000000000004',DATE '2022-05-23');
INSERT INTO agbabullc_hr.payroll_cards VALUES (1001,'4111111111111111','12/29');
INSERT INTO agbabullc_hr.payroll_cards VALUES (1002,'5555555555554444','08/28');
COMMIT;

SELECT COUNT(*) AS employees FROM agbabullc_hr.employees;
