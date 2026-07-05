-- ============================================================
-- PROJECT : ZaposleniOdsustva (Employee Absences)
-- STEP 1  : Database · Schemas · XML Schema Collection
--           Tables (impl layer) · Demo Data
-- ============================================================

-- ============================================================
-- 1.  DATABASE
-- ============================================================
USE master;
GO

IF DB_ID(N'ZaposleniOdsustva') IS NOT NULL
BEGIN
    ALTER DATABASE [ZaposleniOdsustva] SET SINGLE_USER WITH ROLLBACK IMMEDIATE;
    DROP DATABASE [ZaposleniOdsustva];
END
GO

CREATE DATABASE [ZaposleniOdsustva]
    COLLATE Serbian_Cyrillic_100_CI_AS;
GO

USE [ZaposleniOdsustva];
GO

-- ============================================================
-- 2.  SCHEMAS
-- ============================================================
CREATE SCHEMA impl;     -- private implementation (tables, triggers, indexes)
GO
CREATE SCHEMA spec;     -- public ADT specification (procedures, functions, views)
GO
CREATE SCHEMA api_hr;   -- external API → HR application
GO
CREATE SCHEMA api_mgr;  -- external API → Manager application
GO

-- ============================================================
-- 3.  XML SCHEMA COLLECTION
--     Attached to AbsenceReportXml as TYPED XML.
--     Rules from specification:
--       <report>   – document root
--       <title>    – REQUIRED  (minOccurs="1")
--       <note>     – OPTIONAL  (minOccurs="0")
--       <duration> – OPTIONAL  (minOccurs="0")
-- ============================================================
CREATE XML SCHEMA COLLECTION impl.AbsenceReportSchema AS
N'<?xml version="1.0" encoding="utf-16"?>
<xs:schema xmlns:xs="http://www.w3.org/2001/XMLSchema">
  <xs:element name="report">
    <xs:complexType>
      <xs:sequence>
        <xs:element name="title"    type="xs:string" minOccurs="1" maxOccurs="1"/>
        <xs:element name="note"     type="xs:string" minOccurs="0" maxOccurs="1"/>
        <xs:element name="duration" type="xs:string" minOccurs="0" maxOccurs="1"/>
      </xs:sequence>
    </xs:complexType>
  </xs:element>
</xs:schema>';
GO

-- ============================================================
-- 4.  HELPER SCALAR UDF FOR XML CHECK CONSTRAINT
--     SQL Server does NOT allow XML methods (exist(), value(),
--     query()) directly inside CHECK constraints (Msg 423).
--     The workaround required by SQL Server is to wrap the
--     call in a scalar UDF and reference that in the CHECK.
-- ============================================================
CREATE FUNCTION impl.fnCheckAbsenceReportXml
(
    @xml XML(impl.AbsenceReportSchema)
)
RETURNS BIT
WITH SCHEMABINDING
AS
BEGIN
    -- Returns 1 if <title> element exists, 0 otherwise.
    -- The typed XML schema already enforces this via XSD,
    -- but this UDF provides an explicit declarative CHECK layer.
    RETURN @xml.exist('report/title');
END;
GO

-- ============================================================
-- 5.  TABLES  (impl layer)
-- ============================================================

-- ------------------------------------------------------------
-- 5a. impl.tblEmployee
-- ------------------------------------------------------------
CREATE TABLE impl.tblEmployee
(
    Id                INT             NOT NULL
                          IDENTITY(1,1)
                          CONSTRAINT PK_tblEmployee PRIMARY KEY,

    FirstName         NVARCHAR(100)   NOT NULL
                          CONSTRAINT CHK_tblEmployee_FirstName
                              CHECK (FirstName LIKE N'[A-Z]%'),

    LastName          NVARCHAR(100)   NOT NULL
                          CONSTRAINT CHK_tblEmployee_LastName
                              CHECK (LastName LIKE N'[A-Z]%'),

    DateOfEmployment  DATE            NOT NULL
                          CONSTRAINT CHK_tblEmployee_DateOfEmployment
                              CHECK (DateOfEmployment < CAST(GETDATE() AS DATE)),

    Salary            DECIMAL(10, 2)  NOT NULL
                          CONSTRAINT CHK_tblEmployee_Salary
                              CHECK (Salary > 0)
);
GO

-- ------------------------------------------------------------
-- 5b. impl.tblAbsence
--     NOTE: DateFrom < DateTo cannot be enforced declaratively
--     (cross-column same-row comparison) → enforced by trigger
--     in Step 2, as required by the specification.
-- ------------------------------------------------------------
CREATE TABLE impl.tblAbsence
(
    Id                  INT             NOT NULL
                            IDENTITY(1,1)
                            CONSTRAINT PK_tblAbsence PRIMARY KEY,

    AbsenceType         NVARCHAR(30)    NOT NULL
                            CONSTRAINT CHK_tblAbsence_AbsenceType
                                CHECK (AbsenceType IN ('Annual', 'SickLeave', 'Official')),

    DateFrom            DATE            NOT NULL,

    DateTo              DATE            NOT NULL,

    IsApproved          BIT             NOT NULL
                            CONSTRAINT DF_tblAbsence_IsApproved DEFAULT 0,

    -- Typed XML enforces structure via XSD.
    -- UDF-based CHECK adds an explicit declarative guard for <title>.
    AbsenceReportXml    XML(impl.AbsenceReportSchema) NOT NULL
                            CONSTRAINT CHK_tblAbsence_AbsenceReportXml
                                CHECK (impl.fnCheckAbsenceReportXml(AbsenceReportXml) = 1),

    EmployeeId          INT             NOT NULL
                            CONSTRAINT FK_tblAbsence_tblEmployee
                                REFERENCES impl.tblEmployee(Id)
                                ON DELETE CASCADE
                                ON UPDATE NO ACTION
);
GO

-- Index on FK column for join / lookup performance
CREATE INDEX idxAbsenceEmployeeId
    ON impl.tblAbsence (EmployeeId);
GO

-- ------------------------------------------------------------
-- 5c. impl.tblStatistics
--     One row per employee.
--     Maintained automatically by trgCalculateTotalAbsence (Step 2).
-- ------------------------------------------------------------
CREATE TABLE impl.tblStatistics
(
    Id               INT  NOT NULL
                         IDENTITY(1,1)
                         CONSTRAINT PK_tblStatistics PRIMARY KEY,

    EmployeeId       INT  NOT NULL
                         CONSTRAINT UQ_tblStatistics_EmployeeId UNIQUE
                         CONSTRAINT FK_tblStatistics_tblEmployee
                             REFERENCES impl.tblEmployee(Id)
                             ON DELETE CASCADE
                             ON UPDATE NO ACTION,

    TotalDaysAbsence INT  NOT NULL
                         CONSTRAINT DF_tblStatistics_TotalDaysAbsence DEFAULT 0
);
GO

-- ============================================================
-- 6.  DEMO DATA
-- ============================================================

-- 6a. Employees
INSERT INTO impl.tblEmployee (FirstName, LastName, DateOfEmployment, Salary)
VALUES
    ('Marko',   'Petrovic',   '2018-03-15', 85000.00),
    ('Jovana',  'Nikolic',    '2020-07-01', 120000.00),
    ('Stefan',  'Jovanovic',  '2015-11-20', 220000.00),
    ('Milica',  'Stojanovic', '2022-01-10', 168000.00);
GO

-- 6b. Absences
INSERT INTO impl.tblAbsence
    (EmployeeId, AbsenceType, DateFrom,     DateTo,       IsApproved, AbsenceReportXml)
VALUES
    (1, 'Annual',    '2025-07-01', '2025-07-15', 1,
     N'<report><title>Annual leave July</title><note>Approved by director</note></report>'),

    (1, 'SickLeave', '2025-02-10', '2025-02-14', 1,
     N'<report><title>Sick leave February</title><note>Medical certificate attached</note></report>'),

    (2, 'Annual',    '2025-08-01', '2025-08-10', 1,
     N'<report><title>Annual leave August</title></report>'),

    (3, 'Official',  '2025-05-05', '2025-05-06', 1,
     N'<report><title>Business trip</title><duration>2 days</duration></report>'),

    (4, 'Annual',    '2025-09-01', '2025-09-05', 0,
     N'<report><title>Annual leave September</title></report>');
GO

-- 6c. Seed tblStatistics from existing data.
--     The trigger (Step 2) maintains this going forward.
INSERT INTO impl.tblStatistics (EmployeeId, TotalDaysAbsence)
SELECT
    EmployeeId,
    SUM(DATEDIFF(DAY, DateFrom, DateTo)) AS TotalDaysAbsence
FROM impl.tblAbsence
GROUP BY EmployeeId;
GO

-- ============================================================
-- 7.  BOUNDARY-CASE VERIFICATION TESTS
--     Uncomment one block at a time to verify each constraint.
-- ============================================================

-- Test A: FirstName starts with lowercase → CHK_tblEmployee_FirstName
-- INSERT INTO impl.tblEmployee (FirstName, LastName, DateOfEmployment, Salary)
-- VALUES ('marko', 'Petrovic', '2020-01-01', 50000);

-- Test B: Salary = 0 → CHK_tblEmployee_Salary
-- INSERT INTO impl.tblEmployee (FirstName, LastName, DateOfEmployment, Salary)
-- VALUES ('Marko', 'Petrovic', '2020-01-01', 0);

-- Test C: DateOfEmployment in the future → CHK_tblEmployee_DateOfEmployment
-- INSERT INTO impl.tblEmployee (FirstName, LastName, DateOfEmployment, Salary)
-- VALUES ('Marko', 'Petrovic', '2099-01-01', 50000);

-- Test D: Invalid AbsenceType → CHK_tblAbsence_AbsenceType
-- INSERT INTO impl.tblAbsence
--     (EmployeeId, AbsenceType, DateFrom, DateTo, IsApproved, AbsenceReportXml)
-- VALUES (1, 'Vacation', '2025-01-01', '2025-01-05', 1,
--         N'<report><title>Test</title></report>');

-- Test E: XML missing <title> → XSD schema violation
-- INSERT INTO impl.tblAbsence
--     (EmployeeId, AbsenceType, DateFrom, DateTo, IsApproved, AbsenceReportXml)
-- VALUES (1, 'Annual', '2025-01-01', '2025-01-05', 1,
--         N'<report><note>No title here</note></report>');

-- ============================================================
-- 8.  SANITY SELECTS
-- ============================================================
SELECT * FROM impl.tblEmployee;
SELECT * FROM impl.tblAbsence;
SELECT * FROM impl.tblStatistics;
GO
