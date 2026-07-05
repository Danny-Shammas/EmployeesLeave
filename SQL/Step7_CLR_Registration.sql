-- ============================================================
-- PROJECT : ZaposleniOdsustva (Employee Absences)
-- STEP 7  : CLR Registration (Requirements 13 & 16)
--           - Enable CLR on the server
--           - DROP old T-SQL trgLogAbsenceToMailLog (replaced by CLR)
--           - CREATE ASSEMBLY ZaposleniOdsustvaCLR
--           - CREATE FUNCTION spec.fns_WorkingDays   (Req 13)
--           - CREATE TRIGGER impl.TrgLogAbsenceCLR   (Req 16)
--           - sp_settriggerorder
--           - Permissions
--
-- PREREQUISITE: Build ZaposleniOdsustvaCLR project in Release
--   mode first. DLL path:
--   C:\Users\Danny\Desktop\PRP\New folder\prp_gotov\
--   ZaposleniOdsustvaCLR\ZaposleniOdsustvaCLR\bin\Release\
--   ZaposleniOdsustvaCLR.dll
-- ============================================================

USE master;
GO

-- ============================================================
-- 1. ENABLE CLR
-- ============================================================
EXEC sp_configure 'show advanced options', 1;
RECONFIGURE;
GO
EXEC sp_configure 'clr enabled', 1;
RECONFIGURE;
GO

ALTER DATABASE [ZaposleniOdsustva] SET TRUSTWORTHY ON;
GO

USE [ZaposleniOdsustva];
GO

-- ============================================================
-- 2. CLEANUP (safe re-run — drop in correct order)
-- ============================================================
IF OBJECT_ID(N'impl.TrgLogAbsenceCLR', N'TR') IS NOT NULL
    DROP TRIGGER impl.TrgLogAbsenceCLR;
GO

IF OBJECT_ID(N'impl.trgLogAbsenceToMailLog', N'TR') IS NOT NULL
    DROP TRIGGER impl.trgLogAbsenceToMailLog;
GO

IF OBJECT_ID(N'spec.fns_WorkingDays', N'FN') IS NOT NULL
    DROP FUNCTION spec.fns_WorkingDays;
GO

IF EXISTS (SELECT 1 FROM sys.assemblies WHERE name = N'ZaposleniOdsustvaCLR')
    DROP ASSEMBLY ZaposleniOdsustvaCLR;
GO

-- ============================================================
-- 3. REGISTER ASSEMBLY
-- ============================================================
CREATE ASSEMBLY ZaposleniOdsustvaCLR
    FROM N'C:\Users\Danny\Desktop\PRP\New folder\prp_gotov\ZaposleniOdsustvaCLR\ZaposleniOdsustvaCLR\bin\Release\ZaposleniOdsustvaCLR.dll'
    WITH PERMISSION_SET = SAFE;
GO

-- ============================================================
-- 4. REQ 13: CLR SCALAR FUNCTION — spec.fns_WorkingDays
--    Counts working days (Mon-Fri) excluding Serbian holidays.
--    Implemented in C# as ZaposleniOdsustvaCLR.WorkingDays.
-- ============================================================
CREATE FUNCTION spec.fns_WorkingDays
(
    @dateFrom DATETIME,
    @dateTo   DATETIME
)
RETURNS INT
AS EXTERNAL NAME ZaposleniOdsustvaCLR.[ZaposleniOdsustvaCLR.WorkingDays].FnsWorkingDays;
GO

-- ============================================================
-- 5. REQ 16: CLR DML TRIGGER — impl.TrgLogAbsenceCLR
--    Fires AFTER INSERT on impl.tblAbsence.
--    Logs to impl.tblMailLog and sends message via SqlPipe.
--    Implemented in C# as ZaposleniOdsustvaCLR.AbsenceLogTrigger.
-- ============================================================
CREATE TRIGGER impl.TrgLogAbsenceCLR
ON impl.tblAbsence
FOR INSERT
AS EXTERNAL NAME ZaposleniOdsustvaCLR.[ZaposleniOdsustvaCLR.AbsenceLogTrigger].TrgLogAbsenceCLR;
GO

-- ============================================================
-- 6. TRIGGER ORDER — stats trigger must fire first
-- ============================================================
EXEC sp_settriggerorder
    @triggername = N'impl.trgCalculateTotalAbsence',
    @order       = N'First',
    @stmttype    = N'INSERT';
GO

-- ============================================================
-- 7. PERMISSIONS
-- ============================================================
GRANT EXECUTE ON spec.fns_WorkingDays TO DataProviderHR;
GRANT EXECUTE ON spec.fns_WorkingDays TO DataProviderMGR;
GO

-- ============================================================
-- 8. VERIFICATION
-- ============================================================
PRINT '── Test 1: fns_WorkingDays Jan 1-10 2025 (expect 6) ──';
SELECT spec.fns_WorkingDays('2025-01-01', '2025-01-10') AS WorkingDays;
GO

PRINT '── Test 2: CLR vs T-SQL — must match ──';
SELECT
    spec.fns_WorkingDays('2025-07-01', '2025-07-15')           AS CLR_WorkingDays,
    spec.fns_CalculateWorkingDays('2025-07-01', '2025-07-15')  AS TSQL_WorkingDays;
GO

PRINT '── Test 3: CLR trigger — insert absence, check mail log ──';
EXEC api_hr.InsertAbsence
    @employeeId       = 1,
    @absenceType      = N'Official',
    @dateFrom         = '2026-09-01',
    @dateTo           = '2026-09-03',
    @isApproved       = 0,
    @absenceReportXml = N'<report><title>CLR trigger test</title></report>';

SELECT TOP 3 * FROM impl.tblMailLog ORDER BY LoggedAt DESC;
GO

PRINT '── Test 4: Both triggers exist on tblAbsence ──';
SELECT name, type_desc
FROM sys.triggers
WHERE parent_id = OBJECT_ID(N'impl.tblAbsence')
ORDER BY name;
GO
