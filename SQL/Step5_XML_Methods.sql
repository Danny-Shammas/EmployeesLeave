-- ============================================================
-- PROJECT : ZaposleniOdsustva (Employee Absences)
-- STEP 5  : XML Methods (Requirements 10 & 11)
--           - spec.fns_GetReportTitle         (value())
--           - spec.vw_ABSENCE_XML_FULL        (query() + value())
--           - spec.fnt_AbsencesByNoteKeyword  (exist())
--           - spec.vw_ABSENCE_XML_SHREDDED    (nodes())
--           - api_hr wrappers
--           - api_mgr wrappers
--           - Permissions
-- ============================================================

USE [ZaposleniOdsustva];
GO

-- ============================================================
-- 1. SCALAR FUNCTION: spec.fns_GetReportTitle
--    Uses value() to extract the <title> element text.
-- ============================================================
IF OBJECT_ID(N'spec.fns_GetReportTitle', N'FN') IS NOT NULL
    DROP FUNCTION spec.fns_GetReportTitle;
GO

CREATE FUNCTION spec.fns_GetReportTitle
(
    @xml XML
)
RETURNS NVARCHAR(500)
WITH SCHEMABINDING
AS
BEGIN
    RETURN @xml.value('(/report/title)[1]', 'NVARCHAR(500)');
END;
GO

-- ============================================================
-- 2. VIEW: spec.vw_ABSENCE_XML_FULL
--    Uses query() to return the full XML report alongside
--    relational columns, and value() to extract scalar fields.
-- ============================================================
IF OBJECT_ID(N'spec.vw_ABSENCE_XML_FULL', N'V') IS NOT NULL
    DROP VIEW spec.vw_ABSENCE_XML_FULL;
GO

CREATE VIEW spec.vw_ABSENCE_XML_FULL
AS
    SELECT
        a.Id                                                        AS AbsenceId,
        a.EmployeeId,
        spec.fns_EmployeeName(a.EmployeeId)                        AS EmployeeFullName,
        a.AbsenceType,
        a.DateFrom,
        a.DateTo,
        DATEDIFF(DAY, a.DateFrom, a.DateTo)                        AS DaysAbsence,
        a.IsApproved,
        -- query() — returns the full XML fragment
        a.AbsenceReportXml.query('/report')                        AS ReportXmlFull,
        -- value() — extracts scalar <title> text
        a.AbsenceReportXml.value('(/report/title)[1]',
                                  'NVARCHAR(500)')                 AS ReportTitle,
        -- value() — extracts optional <note> text (NULL if absent)
        a.AbsenceReportXml.value('(/report/note)[1]',
                                  'NVARCHAR(MAX)')                 AS ReportNote,
        -- value() — extracts optional <duration> text (NULL if absent)
        a.AbsenceReportXml.value('(/report/duration)[1]',
                                  'NVARCHAR(200)')                 AS ReportDuration
    FROM impl.tblAbsence AS a;
GO

-- ============================================================
-- 3. TABLE-VALUED FUNCTION: spec.fnt_AbsencesByNoteKeyword
--    Uses exist() to filter absences whose <note> contains
--    a given keyword.
-- ============================================================
IF OBJECT_ID(N'spec.fnt_AbsencesByNoteKeyword', N'IF') IS NOT NULL
    DROP FUNCTION spec.fnt_AbsencesByNoteKeyword;
GO

CREATE FUNCTION spec.fnt_AbsencesByNoteKeyword
(
    @keyword NVARCHAR(200)
)
RETURNS TABLE
AS
RETURN
(
    SELECT
        a.Id                                            AS AbsenceId,
        a.EmployeeId,
        spec.fns_EmployeeName(a.EmployeeId)            AS EmployeeFullName,
        a.AbsenceType,
        a.DateFrom,
        a.DateTo,
        DATEDIFF(DAY, a.DateFrom, a.DateTo)            AS DaysAbsence,
        a.IsApproved,
        a.AbsenceReportXml.value('(/report/note)[1]',
                                  'NVARCHAR(MAX)')     AS ReportNote
    FROM impl.tblAbsence AS a
    WHERE a.AbsenceReportXml.exist(
              '/report/note[contains(., sql:variable("@keyword"))]'
          ) = 1
);
GO

-- ============================================================
-- 4. VIEW: spec.vw_ABSENCE_XML_SHREDDED
--    Uses nodes() to shred each XML report into one row
--    per child element (<title>, <note>, <duration>).
-- ============================================================
IF OBJECT_ID(N'spec.vw_ABSENCE_XML_SHREDDED', N'V') IS NOT NULL
    DROP VIEW spec.vw_ABSENCE_XML_SHREDDED;
GO

CREATE VIEW spec.vw_ABSENCE_XML_SHREDDED
AS
    SELECT
        a.Id                                            AS AbsenceId,
        a.EmployeeId,
        spec.fns_EmployeeName(a.EmployeeId)            AS EmployeeFullName,
        a.AbsenceType,
        a.DateFrom,
        a.DateTo,
        x.node.value('local-name(.)',  'NVARCHAR(100)') AS ElementName,
        x.node.value('(.)[1]',         'NVARCHAR(MAX)') AS ElementValue
    FROM impl.tblAbsence AS a
    CROSS APPLY a.AbsenceReportXml.nodes('/report/*') AS x(node);
GO

-- ============================================================
-- 5. API_HR WRAPPERS
-- ============================================================
IF OBJECT_ID(N'api_hr.ABSENCE_XML_FULL', N'V') IS NOT NULL
    DROP VIEW api_hr.ABSENCE_XML_FULL;
GO
CREATE VIEW api_hr.ABSENCE_XML_FULL
AS SELECT * FROM spec.vw_ABSENCE_XML_FULL;
GO

IF OBJECT_ID(N'api_hr.ABSENCE_XML_SHREDDED', N'V') IS NOT NULL
    DROP VIEW api_hr.ABSENCE_XML_SHREDDED;
GO
CREATE VIEW api_hr.ABSENCE_XML_SHREDDED
AS SELECT * FROM spec.vw_ABSENCE_XML_SHREDDED;
GO

IF OBJECT_ID(N'api_hr.SearchAbsencesByNote', N'P') IS NOT NULL
    DROP PROCEDURE api_hr.SearchAbsencesByNote;
GO
CREATE PROCEDURE api_hr.SearchAbsencesByNote (@keyword NVARCHAR(200))
AS BEGIN SET NOCOUNT ON; SELECT * FROM spec.fnt_AbsencesByNoteKeyword(@keyword); END;
GO

-- ============================================================
-- 6. API_MGR WRAPPERS
-- ============================================================
IF OBJECT_ID(N'api_mgr.ABSENCE_XML_SHREDDED', N'V') IS NOT NULL
    DROP VIEW api_mgr.ABSENCE_XML_SHREDDED;
GO
CREATE VIEW api_mgr.ABSENCE_XML_SHREDDED
AS SELECT * FROM spec.vw_ABSENCE_XML_SHREDDED;
GO

IF OBJECT_ID(N'api_mgr.SearchAbsencesByNote', N'P') IS NOT NULL
    DROP PROCEDURE api_mgr.SearchAbsencesByNote;
GO
CREATE PROCEDURE api_mgr.SearchAbsencesByNote (@keyword NVARCHAR(200))
AS BEGIN SET NOCOUNT ON; SELECT * FROM spec.fnt_AbsencesByNoteKeyword(@keyword); END;
GO

-- ============================================================
-- 7. PERMISSIONS
-- ============================================================
GRANT SELECT  ON spec.vw_ABSENCE_XML_FULL         TO DataProviderHR;
GRANT SELECT  ON spec.vw_ABSENCE_XML_SHREDDED     TO DataProviderHR;
GRANT SELECT  ON spec.fnt_AbsencesByNoteKeyword   TO DataProviderHR;
GRANT EXECUTE ON spec.fns_GetReportTitle          TO DataProviderHR;
GRANT SELECT  ON api_hr.ABSENCE_XML_FULL          TO DataProviderHR;
GRANT SELECT  ON api_hr.ABSENCE_XML_SHREDDED      TO DataProviderHR;
GRANT EXECUTE ON api_hr.SearchAbsencesByNote      TO DataProviderHR;

GRANT SELECT  ON spec.vw_ABSENCE_XML_SHREDDED     TO DataProviderMGR;
GRANT SELECT  ON spec.fnt_AbsencesByNoteKeyword   TO DataProviderMGR;
GRANT SELECT  ON api_mgr.ABSENCE_XML_SHREDDED     TO DataProviderMGR;
GRANT EXECUTE ON api_mgr.SearchAbsencesByNote     TO DataProviderMGR;
GO

-- ============================================================
-- 8. VERIFICATION
-- ============================================================
PRINT '── Test 1: vw_ABSENCE_XML_FULL (query + value) ──';
SELECT AbsenceId, EmployeeFullName, ReportTitle, ReportNote, ReportDuration
FROM spec.vw_ABSENCE_XML_FULL;
GO

PRINT '── Test 2: fnt_AbsencesByNoteKeyword (exist) ──';
SELECT * FROM spec.fnt_AbsencesByNoteKeyword(N'director');
GO

PRINT '── Test 3: vw_ABSENCE_XML_SHREDDED (nodes) ──';
SELECT * FROM spec.vw_ABSENCE_XML_SHREDDED ORDER BY AbsenceId, ElementName;
GO
