using System;
using System.Data.SqlTypes;
using Microsoft.SqlServer.Server;
using System.Data.SqlClient;

namespace ZaposleniOdsustvaCLR
{
    public class WorkingDays
    {
        // ============================================================
        // REQ 13: CLR Scalar Function — FnsWorkingDays
        //   Counts working days (Mon-Fri) between two dates,
        //   INCLUSIVE of both start and end date,
        //   excluding Serbian public holidays (fixed-date only).
        // ============================================================
        [SqlFunction(IsDeterministic = true, IsPrecise = true)]
        public static SqlInt32 FnsWorkingDays(SqlDateTime dateFrom, SqlDateTime dateTo)
        {
            if (dateFrom.IsNull || dateTo.IsNull)
                return SqlInt32.Null;

            DateTime start = dateFrom.Value.Date;
            DateTime end = dateTo.Value.Date;

            if (start >= end)
                return new SqlInt32(0);

            int count = 0;
            DateTime current = start;

            // Inclusive of end date — matches T-SQL DATEDIFF-based counting
            while (current <= end)
            {
                DayOfWeek dow = current.DayOfWeek;
                if (dow != DayOfWeek.Saturday &&
                    dow != DayOfWeek.Sunday &&
                    !IsHoliday(current))
                {
                    count++;
                }
                current = current.AddDays(1);
            }

            return new SqlInt32(count);
        }

        private static bool IsHoliday(DateTime date)
        {
            int m = date.Month;
            int d = date.Day;

            return (m == 1 && d == 1)
                || (m == 1 && d == 2)
                || (m == 1 && d == 7)
                || (m == 2 && d == 15)
                || (m == 2 && d == 16)
                || (m == 5 && d == 1)
                || (m == 5 && d == 2)
                || (m == 11 && d == 11);
        }
    }

    public class AbsenceLogTrigger
    {
        // ============================================================
        // REQ 16: CLR DML Trigger — TrgLogAbsenceCLR
        //   Fires AFTER INSERT on impl.tblAbsence.
        //   Logs the new row into impl.tblMailLog and sends
        //   a confirmation message via SqlContext.Pipe.
        // ============================================================
        [SqlTrigger(Name = "impl.TrgLogAbsenceCLR",
                    Target = "impl.tblAbsence",
                    Event = "FOR INSERT")]
        public static void TrgLogAbsenceCLR()
        {
            SqlTriggerContext ctx = SqlContext.TriggerContext;

            if (ctx.TriggerAction != TriggerAction.Insert)
                return;

            SqlPipe pipe = SqlContext.Pipe;

            using (SqlConnection conn = new SqlConnection("context connection=true"))
            {
                conn.Open();

                string selectInserted =
                    @"SELECT Id, EmployeeId, AbsenceType, DateFrom, DateTo, IsApproved
                      FROM INSERTED";

                int[] ids = new int[100];
                int[] empIds = new int[100];
                string[] types = new string[100];
                DateTime[] froms = new DateTime[100];
                DateTime[] tos = new DateTime[100];
                bool[] approveds = new bool[100];
                int rowCount = 0;

                using (SqlCommand selectCmd = new SqlCommand(selectInserted, conn))
                using (SqlDataReader reader = selectCmd.ExecuteReader())
                {
                    while (reader.Read() && rowCount < 100)
                    {
                        ids[rowCount] = reader.GetInt32(0);
                        empIds[rowCount] = reader.GetInt32(1);
                        types[rowCount] = reader.GetString(2);
                        froms[rowCount] = reader.GetDateTime(3);
                        tos[rowCount] = reader.GetDateTime(4);
                        approveds[rowCount] = reader.GetBoolean(5);
                        rowCount++;
                    }
                }

                string insertLog =
                    @"INSERT INTO impl.tblMailLog
                        (AbsenceId, EmployeeId, AbsenceType, DateFrom, DateTo, IsApproved, LoggedAt)
                      VALUES
                        (@AbsenceId, @EmployeeId, @AbsenceType, @DateFrom, @DateTo, @IsApproved, GETDATE())";

                for (int i = 0; i < rowCount; i++)
                {
                    using (SqlCommand insertCmd = new SqlCommand(insertLog, conn))
                    {
                        insertCmd.Parameters.AddWithValue("@AbsenceId", ids[i]);
                        insertCmd.Parameters.AddWithValue("@EmployeeId", empIds[i]);
                        insertCmd.Parameters.AddWithValue("@AbsenceType", types[i]);
                        insertCmd.Parameters.AddWithValue("@DateFrom", froms[i]);
                        insertCmd.Parameters.AddWithValue("@DateTo", tos[i]);
                        insertCmd.Parameters.AddWithValue("@IsApproved", approveds[i]);
                        insertCmd.ExecuteNonQuery();
                    }

                    pipe.Send("[CLR Trigger] Absence ID " + ids[i].ToString() + " logged to tblMailLog.");
                }
            }
        }
    }
}