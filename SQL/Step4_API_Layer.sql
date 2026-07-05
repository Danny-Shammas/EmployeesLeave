-- ============================================================
-- PROJECT : ZaposleniOdsustva (Employee Absences)
-- STEP 4  : API Layer
--           - api_hr  : wrapper views + procedures for HR app
--           - api_mgr : wrapper views for Manager app
--           - Application Roles: DataProviderHR, DataProviderMGR
--           - GRANT / DENY permissions
-- ============================================================

USE [ZaposleniOdsustva];
GO

-- ============================================================
-- 1.  api_hr LAYER
--     HR application can: SELECT, INSERT, DELETE, UPDATE
--     Data delivered in JSON format (requirement §9)
-- ============================================================

-- ------------------------------------------------------------
-- 1a. api_hr.EMPLOYEE  (wrapper view over spec.vw_EMPLOYEE)
-- ------------------------------------------------------------
IF OBJECT_ID('api_hr.EMPLOYEE', 'V') IS NOT NULL
    DROP VIEW api_hr.EMPLOYEE;
GO

CREATE VIEW api_hr.EMPLOYEE
AS
    SELECT
        Id,
        FirstName,
        LastName,
        FullName,
        DateOfEmployment,
        Salary,
        TotalDaysAbsence
    FROM spec.vw_EMPLOYEE;
GO

-- ------------------------------------------------------------
-- 1b. api_hr.ABSENCE  (wrapper view over spec.vw_ABSENCE)
-- ------------------------------------------------------------
IF OBJECT_ID('api_hr.ABSENCE', 'V') IS NOT NULL
    DROP VIEW api_hr.ABSENCE;
GO

CREATE VIEW api_hr.ABSENCE
AS
    SELECT
        Id,
        AbsenceType,
        DateFrom,
        DateTo,
        DaysAbsence,
        IsApproved,
        AbsenceReportXml,
        EmployeeId,
        EmployeeFullName
    FROM spec.vw_ABSENCE;
GO

-- ------------------------------------------------------------
-- 1c. api_hr.EMPLOYEE_JSON
--     Delivers employee data with nested absences in JSON format
--     as required by the spec (§9 FOR JSON PATH).
-- ------------------------------------------------------------
IF OBJECT_ID('api_hr.EMPLOYEE_JSON', 'V') IS NOT NULL
    DROP VIEW api_hr.EMPLOYEE_JSON;
GO

CREATE VIEW api_hr.EMPLOYEE_JSON
AS
    SELECT
        e.Id,
        e.FirstName,
        e.LastName,
        e.DateOfEmployment,
        e.Salary,
        e.TotalDaysAbsence,
        a.Id          AS [Absences.Id],
        a.AbsenceType AS [Absences.AbsenceType],
        a.DateFrom    AS [Absences.DateFrom],
        a.DateTo      AS [Absences.DateTo],
        a.DaysAbsence AS [Absences.DaysAbsence],
        a.IsApproved  AS [Absences.IsApproved]
    FROM spec.vw_EMPLOYEE  e
    LEFT JOIN spec.vw_ABSENCE a ON a.EmployeeId = e.Id;
GO

-- ------------------------------------------------------------
-- 1d. api_hr.InsertAbsence
--     Public wrapper over spec.upr_InsertAbsence.
--     HR app uses this to insert new absences.
-- ------------------------------------------------------------
IF OBJECT_ID('api_hr.InsertAbsence', 'P') IS NOT NULL
    DROP PROCEDURE api_hr.InsertAbsence;
GO

CREATE PROCEDURE api_hr.InsertAbsence
(
    @employeeId       INT,
    @absenceType      NVARCHAR(30),
    @dateFrom         DATE,
    @dateTo           DATE,
    @isApproved       BIT = 0,
    @absenceReportXml XML(impl.AbsenceReportSchema)
)
AS
BEGIN
    SET NOCOUNT ON;
    EXEC spec.upr_InsertAbsence
        @employeeId       = @employeeId,
        @absenceType      = @absenceType,
        @dateFrom         = @dateFrom,
        @dateTo           = @dateTo,
        @isApproved       = @isApproved,
        @absenceReportXml = @absenceReportXml;
END;
GO

-- ------------------------------------------------------------
-- 1e. api_hr.DeleteAbsence
--     Public wrapper over spec.upr_DeleteAbsence.
-- ------------------------------------------------------------
IF OBJECT_ID('api_hr.DeleteAbsence', 'P') IS NOT NULL
    DROP PROCEDURE api_hr.DeleteAbsence;
GO

CREATE PROCEDURE api_hr.DeleteAbsence
(
    @absenceId INT
)
AS
BEGIN
    SET NOCOUNT ON;
    EXEC spec.upr_DeleteAbsence @absenceId = @absenceId;
END;
GO

-- ------------------------------------------------------------
-- 1f. api_hr.UpdateAbsence
--     Allows HR to update an existing absence record.
--     Validates existence, date rule, and absence type.
-- ------------------------------------------------------------
IF OBJECT_ID('api_hr.UpdateAbsence', 'P') IS NOT NULL
    DROP PROCEDURE api_hr.UpdateAbsence;
GO

CREATE PROCEDURE api_hr.UpdateAbsence
(
    @absenceId        INT,
    @absenceType      NVARCHAR(30),
    @dateFrom         DATE,
    @dateTo           DATE,
    @isApproved       BIT,
    @absenceReportXml XML(impl.AbsenceReportSchema)
)
AS
BEGIN
    SET NOCOUNT ON;

    BEGIN TRY

        IF NOT EXISTS (SELECT 1 FROM impl.tblAbsence WHERE Id = @absenceId)
        BEGIN
            DECLARE @absIdStr NVARCHAR(10) = CAST(@absenceId AS NVARCHAR(10));
            RAISERROR('Absence with Id %s does not exist. Cannot update.', 16, 1, @absIdStr);
            RETURN;
        END;

        IF @dateFrom >= @dateTo
        BEGIN
            DECLARE @dateFromStr NVARCHAR(20) = CONVERT(NVARCHAR(20), @dateFrom, 23);
            DECLARE @dateToStr   NVARCHAR(20) = CONVERT(NVARCHAR(20), @dateTo,   23);
            RAISERROR(
                'Business rule violation: DateFrom (%s) must be strictly before DateTo (%s).',
                16, 1, @dateFromStr, @dateToStr
            );
            RETURN;
        END;

        IF @absenceType NOT IN ('Annual', 'SickLeave', 'Official')
        BEGIN
            RAISERROR(
                'Invalid AbsenceType "%s". Allowed values: Annual, SickLeave, Official.',
                16, 1, @absenceType
            );
            RETURN;
        END;

        UPDATE impl.tblAbsence
        SET
            AbsenceType      = @absenceType,
            DateFrom         = @dateFrom,
            DateTo           = @dateTo,
            IsApproved       = @isApproved,
            AbsenceReportXml = @absenceReportXml
        WHERE Id = @absenceId;

    END TRY
    BEGIN CATCH
        DECLARE @errorMessage  NVARCHAR(4000) = ERROR_MESSAGE();
        DECLARE @errorSeverity INT            = ERROR_SEVERITY();
        DECLARE @errorState    INT            = ERROR_STATE();
        RAISERROR(@errorMessage, @errorSeverity, @errorState);
    END CATCH;
END;
GO

-- ============================================================
-- 2.  api_mgr LAYER
--     Manager application: SELECT only, no INSERT/DELETE.
--     Data delivered as relational DataSets (plain SELECT).
--     Per spec: Insert/Delete of employees not exposed here.
-- ============================================================

-- ------------------------------------------------------------
-- 2a. api_mgr.EMPLOYEE  (wrapper view – read only)
-- ------------------------------------------------------------
IF OBJECT_ID('api_mgr.EMPLOYEE', 'V') IS NOT NULL
    DROP VIEW api_mgr.EMPLOYEE;
GO

CREATE VIEW api_mgr.EMPLOYEE
AS
    SELECT
        Id,
        FirstName,
        LastName,
        FullName,
        DateOfEmployment,
        Salary,
        TotalDaysAbsence
    FROM spec.vw_EMPLOYEE;
GO

-- ------------------------------------------------------------
-- 2b. api_mgr.ABSENCE  (wrapper view – read only)
-- ------------------------------------------------------------
IF OBJECT_ID('api_mgr.ABSENCE', 'V') IS NOT NULL
    DROP VIEW api_mgr.ABSENCE;
GO

CREATE VIEW api_mgr.ABSENCE
AS
    SELECT
        Id,
        AbsenceType,
        DateFrom,
        DateTo,
        DaysAbsence,
        IsApproved,
        EmployeeId,
        EmployeeFullName
        -- AbsenceReportXml intentionally omitted for manager view
    FROM spec.vw_ABSENCE;
GO

-- ============================================================
-- 3.  APPLICATION ROLES & PERMISSIONS
--
--     DataProviderHR  – used by HR application
--       GRANT EXECUTE on api_hr procedures
--       GRANT SELECT   on api_hr views
--       DENY  all      on impl and spec schemas
--
--     DataProviderMGR – used by Manager application
--       GRANT SELECT   on api_mgr views only
--       DENY  all      on impl and spec schemas
-- ============================================================

-- Drop roles if they exist (safe re-run)
IF EXISTS (SELECT 1 FROM sys.database_principals WHERE name = 'DataProviderHR' AND type = 'A')
    DROP APPLICATION ROLE DataProviderHR;
GO

IF EXISTS (SELECT 1 FROM sys.database_principals WHERE name = 'DataProviderMGR' AND type = 'A')
    DROP APPLICATION ROLE DataProviderMGR;
GO

-- Create application roles (password required by SQL Server syntax)
CREATE APPLICATION ROLE DataProviderHR
    WITH PASSWORD = 'Hr@Pr0vider!2026';
GO

CREATE APPLICATION ROLE DataProviderMGR
    WITH PASSWORD = 'Mgr@Pr0vider!2026';
GO

-- ------------------------------------------------------------
-- GRANT to DataProviderHR
-- ------------------------------------------------------------

-- Views in api_hr
GRANT SELECT ON api_hr.EMPLOYEE      TO DataProviderHR;
GRANT SELECT ON api_hr.ABSENCE       TO DataProviderHR;
GRANT SELECT ON api_hr.EMPLOYEE_JSON TO DataProviderHR;

-- Procedures in api_hr
GRANT EXECUTE ON api_hr.InsertAbsence TO DataProviderHR;
GRANT EXECUTE ON api_hr.DeleteAbsence TO DataProviderHR;
GRANT EXECUTE ON api_hr.UpdateAbsence TO DataProviderHR;

-- Explicitly DENY direct access to impl and spec
DENY SELECT  ON SCHEMA::impl TO DataProviderHR;
DENY SELECT  ON SCHEMA::spec TO DataProviderHR;
DENY EXECUTE ON SCHEMA::impl TO DataProviderHR;
DENY EXECUTE ON SCHEMA::spec TO DataProviderHR;
GO

-- ------------------------------------------------------------
-- GRANT to DataProviderMGR
-- ------------------------------------------------------------

-- Views in api_mgr (SELECT only – no procedures exposed)
GRANT SELECT ON api_mgr.EMPLOYEE TO DataProviderMGR;
GRANT SELECT ON api_mgr.ABSENCE  TO DataProviderMGR;

-- Explicitly DENY direct access to impl and spec
DENY SELECT  ON SCHEMA::impl TO DataProviderMGR;
DENY SELECT  ON SCHEMA::spec TO DataProviderMGR;
DENY EXECUTE ON SCHEMA::impl TO DataProviderMGR;
DENY EXECUTE ON SCHEMA::spec TO DataProviderMGR;
GO

-- ============================================================
-- 4.  VERIFICATION TESTS
-- ============================================================

-- Test 1: api_hr.EMPLOYEE view
PRINT '── Test 1: api_hr.EMPLOYEE ──';
SELECT * FROM api_hr.EMPLOYEE;
GO

-- Test 2: api_hr.ABSENCE view
PRINT '── Test 2: api_hr.ABSENCE ──';
SELECT Id, AbsenceType, DateFrom, DateTo, DaysAbsence, IsApproved, EmployeeFullName
FROM api_hr.ABSENCE;
GO

-- Test 3: api_hr.EMPLOYEE_JSON – JSON output with nested absences
PRINT '── Test 3: api_hr.EMPLOYEE_JSON as JSON ──';
SELECT *
FROM api_hr.EMPLOYEE_JSON
ORDER BY Id, [Absences.Id]
FOR JSON PATH, ROOT('Employees');
GO

-- Test 4: api_hr.InsertAbsence (via public API)
PRINT '── Test 4: InsertAbsence via api_hr ──';
EXEC api_hr.InsertAbsence
    @employeeId       = 3,
    @absenceType      = 'Annual',
    @dateFrom         = '2025-12-01',
    @dateTo           = '2025-12-08',
    @isApproved       = 1,
    @absenceReportXml = N'<report><title>Annual leave December</title></report>';

SELECT * FROM api_hr.ABSENCE WHERE EmployeeId = 3;
GO

-- Test 5: api_hr.UpdateAbsence
PRINT '── Test 5: UpdateAbsence via api_hr ──';
DECLARE @id INT = (SELECT TOP 1 Id FROM impl.tblAbsence WHERE EmployeeId = 3 AND DateFrom = '2025-12-01');
EXEC api_hr.UpdateAbsence
    @absenceId        = @id,
    @absenceType      = 'Annual',
    @dateFrom         = '2025-12-01',
    @dateTo           = '2025-12-10',
    @isApproved       = 1,
    @absenceReportXml = N'<report><title>Annual leave December extended</title></report>';

SELECT * FROM api_hr.ABSENCE WHERE EmployeeId = 3;
GO

-- Test 6: api_hr.DeleteAbsence
PRINT '── Test 6: DeleteAbsence via api_hr ──';
DECLARE @id INT = (SELECT TOP 1 Id FROM impl.tblAbsence WHERE EmployeeId = 3 AND DateFrom = '2025-12-01');
EXEC api_hr.DeleteAbsence @absenceId = @id;
SELECT * FROM api_hr.ABSENCE WHERE EmployeeId = 3;
GO

-- Test 7: api_mgr views
PRINT '── Test 7: api_mgr.EMPLOYEE ──';
SELECT * FROM api_mgr.EMPLOYEE;

PRINT '── Test 7b: api_mgr.ABSENCE ──';
SELECT * FROM api_mgr.ABSENCE;
GO

-- Test 8: Confirm application roles exist
PRINT '── Test 8: Application roles ──';
SELECT name, type_desc
FROM sys.database_principals
WHERE name IN ('DataProviderHR', 'DataProviderMGR');
GO
