-- ============================================================
-- PROJECT : ZaposleniOdsustva (Employee Absences)
-- STEP 3  : SPEC layer (fixed)
--           - fns_EmployeeName        (scalar function)
--           - fnt_EmployeeAbsences    (table-valued function)
--           - upr_InsertAbsence       (stored procedure)
--           - upr_DeleteAbsence       (stored procedure)
--           - vw_EMPLOYEE             (view)
--           - vw_ABSENCE              (view)
-- ============================================================

USE [ZaposleniOdsustva];
GO

-- ============================================================
-- 1. SCALAR FUNCTION: spec.fns_EmployeeName
-- ============================================================
IF OBJECT_ID('spec.fns_EmployeeName', 'FN') IS NOT NULL
    DROP FUNCTION spec.fns_EmployeeName;
GO

CREATE FUNCTION spec.fns_EmployeeName
(
    @employeeId INT
)
RETURNS NVARCHAR(201)
WITH SCHEMABINDING
AS
BEGIN
    DECLARE @fullName NVARCHAR(201);

    SELECT @fullName = FirstName + ' ' + LastName
    FROM impl.tblEmployee
    WHERE Id = @employeeId;

    RETURN @fullName;
END;
GO

-- ============================================================
-- 2. TABLE-VALUED FUNCTION: spec.fnt_EmployeeAbsences
-- ============================================================
IF OBJECT_ID('spec.fnt_EmployeeAbsences', 'IF') IS NOT NULL
    DROP FUNCTION spec.fnt_EmployeeAbsences;
GO

CREATE FUNCTION spec.fnt_EmployeeAbsences
(
    @employeeId INT
)
RETURNS TABLE
WITH SCHEMABINDING
AS
RETURN
(
    SELECT
        a.Id,
        a.AbsenceType,
        a.DateFrom,
        a.DateTo,
        a.IsApproved,
        a.AbsenceReportXml,
        a.EmployeeId
    FROM impl.tblAbsence a
    WHERE a.EmployeeId = @employeeId
);
GO

-- ============================================================
-- 3. STORED PROCEDURE: spec.upr_InsertAbsence
--    Fix: DATE parameters cast to NVARCHAR before RAISERROR
--         to avoid Msg 2748 (DATE not allowed as substitution param)
-- ============================================================
IF OBJECT_ID('spec.upr_InsertAbsence', 'P') IS NOT NULL
    DROP PROCEDURE spec.upr_InsertAbsence;
GO

CREATE PROCEDURE spec.upr_InsertAbsence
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

    BEGIN TRY

        -- Validate: employee must exist
        IF NOT EXISTS (SELECT 1 FROM impl.tblEmployee WHERE Id = @employeeId)
        BEGIN
            DECLARE @empIdStr NVARCHAR(10) = CAST(@employeeId AS NVARCHAR(10));
            RAISERROR(
                'Employee with Id %s does not exist. Cannot insert absence.',
                16, 1, @empIdStr
            );
            RETURN;
        END;

        -- Validate: business rule DateFrom < DateTo
        -- Cast DATE to NVARCHAR first to avoid Msg 2748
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

        -- Validate: absence type
        IF @absenceType NOT IN ('Annual', 'SickLeave', 'Official')
        BEGIN
            RAISERROR(
                'Invalid AbsenceType "%s". Allowed values: Annual, SickLeave, Official.',
                16, 1, @absenceType
            );
            RETURN;
        END;

        -- All checks passed – insert
        INSERT INTO impl.tblAbsence
            (EmployeeId, AbsenceType, DateFrom, DateTo, IsApproved, AbsenceReportXml)
        VALUES
            (@employeeId, @absenceType, @dateFrom, @dateTo, @isApproved, @absenceReportXml);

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
-- 4. STORED PROCEDURE: spec.upr_DeleteAbsence
-- ============================================================
IF OBJECT_ID('spec.upr_DeleteAbsence', 'P') IS NOT NULL
    DROP PROCEDURE spec.upr_DeleteAbsence;
GO

CREATE PROCEDURE spec.upr_DeleteAbsence
(
    @absenceId INT
)
AS
BEGIN
    SET NOCOUNT ON;

    BEGIN TRY

        IF NOT EXISTS (SELECT 1 FROM impl.tblAbsence WHERE Id = @absenceId)
        BEGIN
            DECLARE @absIdStr NVARCHAR(10) = CAST(@absenceId AS NVARCHAR(10));
            RAISERROR(
                'Absence with Id %s does not exist. Cannot delete.',
                16, 1, @absIdStr
            );
            RETURN;
        END;

        DELETE FROM impl.tblAbsence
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
-- 5. VIEW: spec.vw_EMPLOYEE
--    All employees with absence statistics.
-- ============================================================
IF OBJECT_ID('spec.vw_EMPLOYEE', 'V') IS NOT NULL
    DROP VIEW spec.vw_EMPLOYEE;
GO

CREATE VIEW spec.vw_EMPLOYEE
AS
    SELECT
        e.Id,
        e.FirstName,
        e.LastName,
        spec.fns_EmployeeName(e.Id)   AS FullName,
        e.DateOfEmployment,
        e.Salary,
        ISNULL(s.TotalDaysAbsence, 0) AS TotalDaysAbsence
    FROM impl.tblEmployee    e
    LEFT JOIN impl.tblStatistics s ON s.EmployeeId = e.Id;
GO

-- ============================================================
-- 6. VIEW: spec.vw_ABSENCE
--    All absences with employee full name.
-- ============================================================
IF OBJECT_ID('spec.vw_ABSENCE', 'V') IS NOT NULL
    DROP VIEW spec.vw_ABSENCE;
GO

CREATE VIEW spec.vw_ABSENCE
AS
    SELECT
        a.Id,
        a.AbsenceType,
        a.DateFrom,
        a.DateTo,
        DATEDIFF(DAY, a.DateFrom, a.DateTo)  AS DaysAbsence,
        a.IsApproved,
        a.AbsenceReportXml,
        a.EmployeeId,
        spec.fns_EmployeeName(a.EmployeeId)  AS EmployeeFullName
    FROM impl.tblAbsence a;
GO

-- ============================================================
-- VERIFICATION TESTS
-- ============================================================

-- Test 1: Scalar function
PRINT '── Test 1: fns_EmployeeName(1) – expect: Marko Petrovic ──';
SELECT spec.fns_EmployeeName(1) AS FullName;
GO

-- Test 2: TVF
PRINT '── Test 2: fnt_EmployeeAbsences(1) – expect 2 rows ──';
SELECT * FROM spec.fnt_EmployeeAbsences(1);
GO

-- Test 3: Valid insert
PRINT '── Test 3: Valid insert via upr_InsertAbsence – expect 3 rows for employee 2 ──';
EXEC spec.upr_InsertAbsence
    @employeeId       = 2,
    @absenceType      = 'SickLeave',
    @dateFrom         = '2025-11-01',
    @dateTo           = '2025-11-05',
    @isApproved       = 0,
    @absenceReportXml = N'<report><title>Sick leave November</title></report>';

SELECT * FROM spec.fnt_EmployeeAbsences(2);
GO

-- Test 4: Non-existent employee (expect error)
PRINT '── Test 4: Non-existent employee (expect error) ──';
BEGIN TRY
    EXEC spec.upr_InsertAbsence
        @employeeId       = 999,
        @absenceType      = 'Annual',
        @dateFrom         = '2025-12-01',
        @dateTo           = '2025-12-10',
        @absenceReportXml = N'<report><title>Test</title></report>';
END TRY
BEGIN CATCH
    PRINT 'PASS – Error caught: ' + ERROR_MESSAGE();
END CATCH;
GO

-- Test 5: DateFrom >= DateTo (expect error)
PRINT '── Test 5: Bad dates (expect error) ──';
BEGIN TRY
    EXEC spec.upr_InsertAbsence
        @employeeId       = 1,
        @absenceType      = 'Annual',
        @dateFrom         = '2025-12-10',
        @dateTo           = '2025-12-01',
        @absenceReportXml = N'<report><title>Test</title></report>';
END TRY
BEGIN CATCH
    PRINT 'PASS – Error caught: ' + ERROR_MESSAGE();
END CATCH;
GO

-- Test 6: Delete the row inserted in Test 3
PRINT '── Test 6: Delete absence from Test 3 – expect 2 rows for employee 2 ──';
DECLARE @absenceId INT = (
    SELECT TOP 1 Id
    FROM impl.tblAbsence
    WHERE EmployeeId = 2 AND DateFrom = '2025-11-01'
);
EXEC spec.upr_DeleteAbsence @absenceId = @absenceId;
SELECT * FROM spec.fnt_EmployeeAbsences(2);
GO

-- Test 7: vw_EMPLOYEE
PRINT '── Test 7: vw_EMPLOYEE – expect 4 rows with statistics ──';
SELECT * FROM spec.vw_EMPLOYEE;
GO

-- Test 8: vw_ABSENCE
PRINT '── Test 8: vw_ABSENCE – expect 5 rows with full names ──';
SELECT Id, AbsenceType, DateFrom, DateTo, DaysAbsence, IsApproved, EmployeeFullName
FROM spec.vw_ABSENCE;
GO
