-- ============================================================
-- PROJECT : ZaposleniOdsustva (Employee Absences)
-- STEP 2  : DML Trigger trgCalculateTotalAbsence
--           Fixed: THROW replaced with RAISERROR (pre-2012 compat)
-- ============================================================

USE [ZaposleniOdsustva];
GO

IF OBJECT_ID('impl.trgCalculateTotalAbsence', 'TR') IS NOT NULL
    DROP TRIGGER impl.trgCalculateTotalAbsence;
GO

CREATE TRIGGER impl.trgCalculateTotalAbsence
ON impl.tblAbsence
AFTER INSERT, UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;

    BEGIN TRY

        -- ----------------------------------------------------
        -- STEP 1: Business rule – DateFrom must be before DateTo
        -- Only applies to INSERT/UPDATE (INSERTED is empty on DELETE)
        -- ----------------------------------------------------
        IF EXISTS
        (
            SELECT 1
            FROM inserted
            WHERE DateFrom >= DateTo
        )
        BEGIN
            RAISERROR(
                'Business rule violation: DateFrom must be strictly before DateTo.',
                16,  -- severity
                1    -- state
            );
            RETURN;
        END;

        -- ----------------------------------------------------
        -- STEP 2: Collect affected EmployeeIds
        -- ----------------------------------------------------
        DECLARE @AffectedEmployees TABLE (EmployeeId INT NOT NULL);

        INSERT INTO @AffectedEmployees (EmployeeId)
        SELECT DISTINCT EmployeeId FROM inserted
        UNION
        SELECT DISTINCT EmployeeId FROM deleted;

        -- ----------------------------------------------------
        -- STEP 3: UPSERT tblStatistics for affected employees
        -- ----------------------------------------------------
        MERGE impl.tblStatistics AS target
        USING
        (
            SELECT
                ae.EmployeeId,
                ISNULL(SUM(DATEDIFF(DAY, a.DateFrom, a.DateTo)), 0) AS TotalDaysAbsence
            FROM @AffectedEmployees ae
            LEFT JOIN impl.tblAbsence a ON a.EmployeeId = ae.EmployeeId
            GROUP BY ae.EmployeeId
        ) AS source (EmployeeId, TotalDaysAbsence)
        ON target.EmployeeId = source.EmployeeId

        WHEN MATCHED THEN
            UPDATE SET target.TotalDaysAbsence = source.TotalDaysAbsence

        WHEN NOT MATCHED BY TARGET THEN
            INSERT (EmployeeId, TotalDaysAbsence)
            VALUES (source.EmployeeId, source.TotalDaysAbsence);

    END TRY
    BEGIN CATCH

        DECLARE @ErrorMessage  NVARCHAR(4000) = ERROR_MESSAGE();
        DECLARE @ErrorSeverity INT            = ERROR_SEVERITY();
        DECLARE @ErrorState    INT            = ERROR_STATE();

        RAISERROR(@ErrorMessage, @ErrorSeverity, @ErrorState);

    END CATCH;
END;
GO

-- ============================================================
-- VERIFICATION TESTS
-- ============================================================

-- Test 1: INSERT with DateFrom >= DateTo → must FAIL
PRINT '── Test 1: DateFrom >= DateTo on INSERT (expect error) ──';
BEGIN TRY
    INSERT INTO impl.tblAbsence
        (EmployeeId, AbsenceType, DateFrom, DateTo, IsApproved, AbsenceReportXml)
    VALUES
        (1, 'Annual', '2025-03-10', '2025-03-05', 1,
         N'<report><title>Bad dates</title></report>');
    PRINT 'ERROR: Insert should have been rejected!';
END TRY
BEGIN CATCH
    PRINT 'PASS – Error caught: ' + ERROR_MESSAGE();
END CATCH;
GO

-- Test 2: Valid INSERT → employee 1 goes from 18 to 23 days
PRINT '── Test 2: Valid INSERT – expect 23 days for employee 1 ──';
INSERT INTO impl.tblAbsence
    (EmployeeId, AbsenceType, DateFrom, DateTo, IsApproved, AbsenceReportXml)
VALUES
    (1, 'Official', '2025-10-01', '2025-10-06', 1,
     N'<report><title>Business trip October</title></report>');

SELECT EmployeeId, TotalDaysAbsence
FROM impl.tblStatistics
WHERE EmployeeId = 1;
GO

-- Test 3: UPDATE DateTo → employee 1 goes from 23 to 25 days
PRINT '── Test 3: UPDATE DateTo – expect 25 days for employee 1 ──';
UPDATE impl.tblAbsence
SET DateTo = '2025-10-08'
WHERE EmployeeId = 1
  AND DateFrom   = '2025-10-01';

SELECT EmployeeId, TotalDaysAbsence
FROM impl.tblStatistics
WHERE EmployeeId = 1;
GO

-- Test 4: DELETE test row → employee 1 reverts to 18 days
PRINT '── Test 4: DELETE test row – expect 18 days for employee 1 ──';
DELETE FROM impl.tblAbsence
WHERE EmployeeId = 1
  AND DateFrom   = '2025-10-01';

SELECT EmployeeId, TotalDaysAbsence
FROM impl.tblStatistics
WHERE EmployeeId = 1;
GO

-- Test 5: UPDATE with invalid dates → must FAIL
PRINT '── Test 5: UPDATE with DateFrom >= DateTo (expect error) ──';
BEGIN TRY
    UPDATE impl.tblAbsence
    SET DateFrom = '2025-08-10', DateTo = '2025-08-01'
    WHERE EmployeeId = 2;
    PRINT 'ERROR: Update should have been rejected!';
END TRY
BEGIN CATCH
    PRINT 'PASS – Error caught: ' + ERROR_MESSAGE();
END CATCH;
GO

-- Final state
PRINT '── Final state of tblStatistics ──';
SELECT s.EmployeeId, e.FirstName, e.LastName, s.TotalDaysAbsence
FROM impl.tblStatistics s
JOIN impl.tblEmployee   e ON e.Id = s.EmployeeId
ORDER BY s.EmployeeId;
GO
