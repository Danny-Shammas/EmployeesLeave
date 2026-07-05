-- ============================================================
-- PROJECT : ZaposleniOdsustva (Employee Absences)
-- STEP 6  : Advanced Logic (Requirements 12 & 14)
--           - spec.upr_ModifyAbsenceReportXml  (XML DML — Req 12)
--           - spec.upr_SearchAbsencesDynamic   (sp_executesql — Req 14)
--           - api_hr.MAIL_LOG                  (wrapper view — arch fix)
--           - api_mgr.MAIL_LOG                 (wrapper view — arch fix)
--           - sp_settriggerorder               (trigger order fix)
--           - Permissions
-- ============================================================

USE [ZaposleniOdsustva];
GO

-- ============================================================
-- 1. REQUIREMENT 12: spec.upr_ModifyAbsenceReportXml
--    XML DML — modify() with insert and replace value of.
--    Adds <note> or <duration> if absent, then updates value.
-- ============================================================
IF OBJECT_ID(N'spec.upr_ModifyAbsenceReportXml', N'P') IS NOT NULL
    DROP PROCEDURE spec.upr_ModifyAbsenceReportXml;
GO

CREATE PROCEDURE spec.upr_ModifyAbsenceReportXml
(
    @absenceId    INT,
    @noteText     NVARCHAR(MAX) = NULL,
    @durationText NVARCHAR(50)  = NULL
)
AS
BEGIN
    SET NOCOUNT ON;

    BEGIN TRY

        IF NOT EXISTS (SELECT 1 FROM impl.tblAbsence WHERE Id = @absenceId)
        BEGIN
            DECLARE @absIdStr NVARCHAR(10) = CAST(@absenceId AS NVARCHAR(10));
            RAISERROR('Absence with Id %s does not exist.', 16, 1, @absIdStr);
            RETURN;
        END;

        DECLARE @xml XML;
        SELECT @xml = AbsenceReportXml
        FROM impl.tblAbsence
        WHERE Id = @absenceId;

        -- ---- <note> ----
        IF @noteText IS NOT NULL
        BEGIN
            -- insert the element if it does not exist yet
            IF @xml.exist('/report/note') = 0
                SET @xml.modify('insert <note/> as last into (/report)[1]');

            -- replace value of existing (or just-inserted) text node
            IF @xml.exist('/report/note/text()') = 1
                SET @xml.modify('
                    replace value of (/report/note/text())[1]
                    with sql:variable("@noteText")
                ');
            ELSE
                -- element exists but is empty — insert a text node
                SET @xml.modify('
                    insert text{sql:variable("@noteText")}
                    into (/report/note)[1]
                ');
        END;

        -- ---- <duration> ----
        IF @durationText IS NOT NULL
        BEGIN
            IF @xml.exist('/report/duration') = 0
                SET @xml.modify('insert <duration/> as last into (/report)[1]');

            IF @xml.exist('/report/duration/text()') = 1
                SET @xml.modify('
                    replace value of (/report/duration/text())[1]
                    with sql:variable("@durationText")
                ');
            ELSE
                SET @xml.modify('
                    insert text{sql:variable("@durationText")}
                    into (/report/duration)[1]
                ');
        END;

        UPDATE impl.tblAbsence
        SET AbsenceReportXml = @xml
        WHERE Id = @absenceId;

        -- Return the updated row so the caller can confirm
        SELECT
            a.Id            AS AbsenceId,
            a.AbsenceReportXml,
            a.AbsenceReportXml.value('(/report/title)[1]',    'NVARCHAR(500)') AS Title,
            a.AbsenceReportXml.value('(/report/note)[1]',     'NVARCHAR(MAX)') AS Note,
            a.AbsenceReportXml.value('(/report/duration)[1]', 'NVARCHAR(200)') AS Duration
        FROM impl.tblAbsence a
        WHERE a.Id = @absenceId;

    END TRY
    BEGIN CATCH
        DECLARE @errorMessage  NVARCHAR(4000) = ERROR_MESSAGE();
        DECLARE @errorSeverity INT            = ERROR_SEVERITY();
        DECLARE @errorState    INT            = ERROR_STATE();
        RAISERROR(@errorMessage, @errorSeverity, @errorState);
    END CATCH;
END;
GO

-- api_hr wrapper
IF OBJECT_ID(N'api_hr.ModifyAbsenceReportXml', N'P') IS NOT NULL
    DROP PROCEDURE api_hr.ModifyAbsenceReportXml;
GO

CREATE PROCEDURE api_hr.ModifyAbsenceReportXml
(
    @absenceId    INT,
    @noteText     NVARCHAR(MAX) = NULL,
    @durationText NVARCHAR(50)  = NULL
)
AS
BEGIN
    SET NOCOUNT ON;
    EXEC spec.upr_ModifyAbsenceReportXml
        @absenceId    = @absenceId,
        @noteText     = @noteText,
        @durationText = @durationText;
END;
GO

-- ============================================================
-- 2. REQUIREMENT 14: spec.upr_SearchAbsencesDynamic
--    Dynamic SQL via sp_executesql — safe parameterised query.
--    Filters by year, absence type, and approval status.
-- ============================================================
IF OBJECT_ID(N'spec.upr_SearchAbsencesDynamic', N'P') IS NOT NULL
    DROP PROCEDURE spec.upr_SearchAbsencesDynamic;
GO

CREATE PROCEDURE spec.upr_SearchAbsencesDynamic
(
    @year        INT           = NULL,
    @absenceType NVARCHAR(50)  = NULL,
    @isApproved  BIT           = NULL
)
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @sql NVARCHAR(MAX) =
        N'SELECT
            a.Id              AS AbsenceId,
            a.EmployeeId,
            e.FirstName,
            e.LastName,
            a.AbsenceType,
            a.DateFrom,
            a.DateTo,
            DATEDIFF(DAY, a.DateFrom, a.DateTo) AS DaysAbsence,
            a.IsApproved
        FROM impl.tblAbsence  AS a
        INNER JOIN impl.tblEmployee AS e ON e.Id = a.EmployeeId
        WHERE 1 = 1';

    IF @year IS NOT NULL
        SET @sql += N' AND YEAR(a.DateFrom) = @pYear';

    IF @absenceType IS NOT NULL
        SET @sql += N' AND a.AbsenceType = @pAbsenceType';

    IF @isApproved IS NOT NULL
        SET @sql += N' AND a.IsApproved = @pIsApproved';

    SET @sql += N' ORDER BY a.DateFrom DESC;';

    DECLARE @paramDef NVARCHAR(500) =
        N'@pYear        INT,
          @pAbsenceType NVARCHAR(50),
          @pIsApproved  BIT';

    EXEC sp_executesql
        @sql,
        @paramDef,
        @pYear        = @year,
        @pAbsenceType = @absenceType,
        @pIsApproved  = @isApproved;
END;
GO

-- api_mgr wrapper (Req 14 says "call from api_mgr")
IF OBJECT_ID(N'api_mgr.SearchAbsencesDynamic', N'P') IS NOT NULL
    DROP PROCEDURE api_mgr.SearchAbsencesDynamic;
GO

CREATE PROCEDURE api_mgr.SearchAbsencesDynamic
(
    @year        INT           = NULL,
    @absenceType NVARCHAR(50)  = NULL,
    @isApproved  BIT           = NULL
)
AS
BEGIN
    SET NOCOUNT ON;
    EXEC spec.upr_SearchAbsencesDynamic
        @year        = @year,
        @absenceType = @absenceType,
        @isApproved  = @isApproved;
END;
GO

-- api_hr wrapper too (C# app calls it from HR side as well)
IF OBJECT_ID(N'api_hr.SearchAbsencesDynamic', N'P') IS NOT NULL
    DROP PROCEDURE api_hr.SearchAbsencesDynamic;
GO

CREATE PROCEDURE api_hr.SearchAbsencesDynamic
(
    @year        INT           = NULL,
    @absenceType NVARCHAR(50)  = NULL,
    @isApproved  BIT           = NULL
)
AS
BEGIN
    SET NOCOUNT ON;
    EXEC spec.upr_SearchAbsencesDynamic
        @year        = @year,
        @absenceType = @absenceType,
        @isApproved  = @isApproved;
END;
GO

-- ============================================================
-- 3. ARCHITECTURE FIX: route tblMailLog through API views
--    DataProvider roles must never touch impl directly.
-- ============================================================
IF OBJECT_ID(N'api_hr.MAIL_LOG', N'V') IS NOT NULL
    DROP VIEW api_hr.MAIL_LOG;
GO

CREATE VIEW api_hr.MAIL_LOG
AS
    SELECT
        Id,
        AbsenceId,
        EmployeeId,
        AbsenceType,
        DateFrom,
        DateTo,
        IsApproved,
        LoggedAt
    FROM impl.tblMailLog;
GO

IF OBJECT_ID(N'api_mgr.MAIL_LOG', N'V') IS NOT NULL
    DROP VIEW api_mgr.MAIL_LOG;
GO

CREATE VIEW api_mgr.MAIL_LOG
AS
    SELECT
        Id,
        AbsenceId,
        EmployeeId,
        AbsenceType,
        DateFrom,
        DateTo,
        IsApproved,
        LoggedAt
    FROM impl.tblMailLog;
GO

-- ============================================================
-- 4. TRIGGER ORDER FIX
--    trgCalculateTotalAbsence must fire before
--    trgLogAbsenceToMailLog so statistics are up to date
--    before the log entry is written.
-- ============================================================
EXEC sp_settriggerorder
    @triggername = N'impl.trgCalculateTotalAbsence',
    @order       = N'First',
    @stmttype    = N'INSERT';
GO

EXEC sp_settriggerorder
    @triggername = N'impl.trgCalculateTotalAbsence',
    @order       = N'First',
    @stmttype    = N'UPDATE';
GO

EXEC sp_settriggerorder
    @triggername = N'impl.trgCalculateTotalAbsence',
    @order       = N'First',
    @stmttype    = N'DELETE';
GO

-- ============================================================
-- 5. PERMISSIONS
-- ============================================================

-- XML DML procedure
GRANT EXECUTE ON spec.upr_ModifyAbsenceReportXml  TO DataProviderHR;
DENY  EXECUTE ON spec.upr_ModifyAbsenceReportXml  TO DataProviderMGR;

GRANT EXECUTE ON api_hr.ModifyAbsenceReportXml    TO DataProviderHR;

-- Dynamic search procedure
GRANT EXECUTE ON spec.upr_SearchAbsencesDynamic   TO DataProviderHR;
GRANT EXECUTE ON spec.upr_SearchAbsencesDynamic   TO DataProviderMGR;

GRANT EXECUTE ON api_hr.SearchAbsencesDynamic     TO DataProviderHR;
GRANT EXECUTE ON api_mgr.SearchAbsencesDynamic    TO DataProviderMGR;

-- MailLog views (SELECT only — no INSERT directly from roles)
GRANT SELECT ON api_hr.MAIL_LOG                   TO DataProviderHR;
GRANT SELECT ON api_mgr.MAIL_LOG                  TO DataProviderMGR;
GO

-- ============================================================
-- 6. VERIFICATION
-- ============================================================

-- Test 1: XML DML — add note and duration to absence ID 3
--         (absence 3 currently has only <title>)
PRINT '── Test 1: upr_ModifyAbsenceReportXml — add note + duration ──';
EXEC spec.upr_ModifyAbsenceReportXml
    @absenceId    = 3,
    @noteText     = N'Approved by manager',
    @durationText = N'1 day';
GO

-- Test 2: XML DML — replace the note on absence ID 1
PRINT '── Test 2: upr_ModifyAbsenceReportXml — replace existing note ──';
EXEC spec.upr_ModifyAbsenceReportXml
    @absenceId = 1,
    @noteText  = N'Approved by director (updated)';
GO

-- Test 3: XML DML — non-existent absence should raise error
PRINT '── Test 3: upr_ModifyAbsenceReportXml — bad ID (expect error) ──';
EXEC spec.upr_ModifyAbsenceReportXml @absenceId = 9999, @noteText = N'test';
GO

-- Test 4: Dynamic SQL — all absences in 2025
PRINT '── Test 4: upr_SearchAbsencesDynamic — year 2025 ──';
EXEC spec.upr_SearchAbsencesDynamic @year = 2025;
GO

-- Test 5: Dynamic SQL — approved Annual absences only
PRINT '── Test 5: upr_SearchAbsencesDynamic — Annual + approved ──';
EXEC spec.upr_SearchAbsencesDynamic @absenceType = N'Annual', @isApproved = 1;
GO

-- Test 6: Dynamic SQL — no filters (all absences)
PRINT '── Test 6: upr_SearchAbsencesDynamic — no filters ──';
EXEC spec.upr_SearchAbsencesDynamic;
GO

-- Test 7: MailLog view
PRINT '── Test 7: api_hr.MAIL_LOG ──';
SELECT * FROM api_hr.MAIL_LOG ORDER BY LoggedAt DESC;
GO
