using System;
using System.Collections.Generic;
using System.Data;
using System.Linq;
using System.Text;
using System.Threading.Tasks;
using Domen;
using Microsoft.Data.SqlClient;

namespace Baza
{
    public class DBBroker
    {
        DBConnection connection;

        private static DBBroker instance;

        private DBBroker()
        {
            connection = new DBConnection();
        }

        public static DBBroker Instance
        {
            get
            {
                if (instance == null)
                    instance = new DBBroker();
                return instance;
            }
        }

        private string FormatDatum(object val)
        {
            if (val == DBNull.Value || val == null) return "";
            if (val is DateTime dt) return dt.ToString("dd.MM.yyyy.");
            if (DateTime.TryParse(val.ToString(), out DateTime parsed)) return parsed.ToString("dd.MM.yyyy.");
            return val.ToString() ?? "";
        }

        private void PrikaziGresku(Exception ex, string operacija)
        {
            if (ex is SqlException sqlEx)
            {
                switch (sqlEx.Number)
                {
                    case 2627:
                    case 2601:
                        Console.WriteLine($"[Error] {operacija}: A record with this data already exists (duplicate).");
                        break;
                    case 547:
                        if (sqlEx.Message.Contains("FOREIGN KEY"))
                            Console.WriteLine($"[Error] {operacija}: Referenced record does not exist in the database.");
                        else if (sqlEx.Message.Contains("CHECK"))
                            Console.WriteLine($"[Error] {operacija}: Data does not satisfy database constraints.");
                        else
                            Console.WriteLine($"[Error] {operacija}: Data integrity violation.");
                        break;
                    case 515:
                        Console.WriteLine($"[Error] {operacija}: A required field was not filled in.");
                        break;
                    case 8152:
                        Console.WriteLine($"[Error] {operacija}: Input text is too long for the given field.");
                        break;
                    default:
                        Console.WriteLine($"[Error] {operacija}: {sqlEx.Message}");
                        break;
                }
            }
            else
            {
                Console.WriteLine($"[Error] {operacija}: {ex.Message}");
            }
        }

        // --------------------------------------------------------
        // 1. GET ALL EMPLOYEES  (api_hr.EMPLOYEE)
        // --------------------------------------------------------
        public void GetAllEmployees()
        {
            try
            {
                connection.OpenConnection();
                SqlCommand command = connection.createCommand();
                command.CommandText = "SELECT * FROM api_hr.EMPLOYEE ORDER BY Id";
                command.CommandType = CommandType.Text;
                using SqlDataReader reader = command.ExecuteReader();

                Console.WriteLine("\nEMPLOYEES");
                Console.WriteLine(new string('-', 90));
                Console.WriteLine(
                    $"{"ID",-5} {"First Name",-15} {"Last Name",-15} {"Employed",-14} {"Salary",12} {"Total Absence Days",10}"
                );
                Console.WriteLine(new string('-', 90));

                while (reader.Read())
                {
                    Console.WriteLine(
                        $"{reader["Id"],-5} {reader["FirstName"],-15} {reader["LastName"],-15} " +
                        $"{FormatDatum(reader["DateOfEmployment"]),-14} {reader["Salary"],12} {reader["TotalDaysAbsence"],10}"
                    );
                }
            }
            catch (Exception ex) { PrikaziGresku(ex, "Get all employees"); }
            finally { connection.CloseConnection(); }
        }

        // --------------------------------------------------------
        // 2. GET ALL ABSENCES  (api_hr.ABSENCE)
        // --------------------------------------------------------
        public void GetAllAbsences()
        {
            try
            {
                connection.OpenConnection();
                SqlCommand command = connection.createCommand();
                command.CommandText = "SELECT * FROM api_hr.ABSENCE ORDER BY DateFrom DESC";
                command.CommandType = CommandType.Text;
                using SqlDataReader reader = command.ExecuteReader();

                Console.WriteLine("\nABSENCES");
                Console.WriteLine(new string('-', 110));
                Console.WriteLine(
                    $"{"ID",-5} {"Type",-12} {"From",-14} {"To",-14} {"Days",5} {"Approved",-10} {"Employee",-25}"
                );
                Console.WriteLine(new string('-', 110));

                while (reader.Read())
                {
                    Console.WriteLine(
                        $"{reader["Id"],-5} {reader["AbsenceType"],-12} " +
                        $"{FormatDatum(reader["DateFrom"]),-14} {FormatDatum(reader["DateTo"]),-14} " +
                        $"{reader["DaysAbsence"],5} {(Convert.ToBoolean(reader["IsApproved"]) ? "Yes" : "No"),-10} " +
                        $"{reader["EmployeeFullName"],-25}"
                    );
                }
            }
            catch (Exception ex) { PrikaziGresku(ex, "Get all absences"); }
            finally { connection.CloseConnection(); }
        }

        // --------------------------------------------------------
        // 3. GET ABSENCES FOR ONE EMPLOYEE
        // --------------------------------------------------------
        public void GetEmployeeAbsences(int employeeId)
        {
            try
            {
                connection.OpenConnection();
                SqlCommand command = connection.createCommand();
                command.CommandText = "SELECT * FROM spec.fnt_EmployeeAbsences(@EmployeeId)";
                command.CommandType = CommandType.Text;
                command.Parameters.AddWithValue("@EmployeeId", employeeId);
                using SqlDataReader reader = command.ExecuteReader();

                Console.WriteLine($"\nABSENCES FOR EMPLOYEE ID {employeeId}");
                Console.WriteLine(new string('-', 80));
                Console.WriteLine($"{"ID",-5} {"Type",-12} {"From",-14} {"To",-14} {"Approved",-10}");
                Console.WriteLine(new string('-', 80));

                bool any = false;
                while (reader.Read())
                {
                    any = true;
                    Console.WriteLine(
                        $"{reader["Id"],-5} {reader["AbsenceType"],-12} " +
                        $"{FormatDatum(reader["DateFrom"]),-14} {FormatDatum(reader["DateTo"]),-14} " +
                        $"{(Convert.ToBoolean(reader["IsApproved"]) ? "Yes" : "No"),-10}"
                    );
                }
                if (!any) Console.WriteLine("No absences found for this employee.");
            }
            catch (Exception ex) { PrikaziGresku(ex, "Get employee absences"); }
            finally { connection.CloseConnection(); }
        }

        // --------------------------------------------------------
        // 4. INSERT ABSENCE  (api_hr.InsertAbsence)
        // --------------------------------------------------------
        public void InsertAbsence(int employeeId, string absenceType, DateTime dateFrom, DateTime dateTo, bool isApproved, string xmlReport)
        {
            try
            {
                connection.OpenConnection();
                connection.BeginTransaction();
                SqlCommand command = connection.createCommand();
                command.CommandText = "api_hr.InsertAbsence";
                command.CommandType = CommandType.StoredProcedure;
                command.Parameters.AddWithValue("@employeeId", employeeId);
                command.Parameters.AddWithValue("@absenceType", absenceType);
                command.Parameters.AddWithValue("@dateFrom", dateFrom);
                command.Parameters.AddWithValue("@dateTo", dateTo);
                command.Parameters.AddWithValue("@isApproved", isApproved);
                command.Parameters.AddWithValue("@absenceReportXml", xmlReport);
                command.ExecuteNonQuery();
                Console.WriteLine("Absence successfully inserted.");
                connection.Commit();
            }
            catch (Exception ex) { connection.RollBack(); PrikaziGresku(ex, "Insert absence"); }
            finally { connection.CloseConnection(); }
        }

        // --------------------------------------------------------
        // 5. UPDATE ABSENCE  (api_hr.UpdateAbsence)
        // --------------------------------------------------------
        public void UpdateAbsence(int absenceId, string absenceType, DateTime dateFrom, DateTime dateTo, bool isApproved, string xmlReport)
        {
            try
            {
                connection.OpenConnection();
                connection.BeginTransaction();
                SqlCommand command = connection.createCommand();
                command.CommandText = "api_hr.UpdateAbsence";
                command.CommandType = CommandType.StoredProcedure;
                command.Parameters.AddWithValue("@absenceId", absenceId);
                command.Parameters.AddWithValue("@absenceType", absenceType);
                command.Parameters.AddWithValue("@dateFrom", dateFrom);
                command.Parameters.AddWithValue("@dateTo", dateTo);
                command.Parameters.AddWithValue("@isApproved", isApproved);
                command.Parameters.AddWithValue("@absenceReportXml", xmlReport);
                command.ExecuteNonQuery();
                Console.WriteLine("Absence successfully updated.");
                connection.Commit();
            }
            catch (Exception ex) { connection.RollBack(); PrikaziGresku(ex, "Update absence"); }
            finally { connection.CloseConnection(); }
        }

        // --------------------------------------------------------
        // 6. DELETE ABSENCE  (api_hr.DeleteAbsence)
        // --------------------------------------------------------
        public void DeleteAbsence(int absenceId)
        {
            try
            {
                connection.OpenConnection();
                connection.BeginTransaction();
                SqlCommand command = connection.createCommand();
                command.CommandText = "api_hr.DeleteAbsence";
                command.CommandType = CommandType.StoredProcedure;
                command.Parameters.AddWithValue("@absenceId", absenceId);
                command.ExecuteNonQuery();
                Console.WriteLine("Absence successfully deleted.");
                connection.Commit();
            }
            catch (Exception ex) { connection.RollBack(); PrikaziGresku(ex, "Delete absence"); }
            finally { connection.CloseConnection(); }
        }

        // --------------------------------------------------------
        // 7. GET EMPLOYEES JSON  (api_hr.EMPLOYEE_JSON)
        // --------------------------------------------------------
        public void GetEmployeesJson()
        {
            try
            {
                connection.OpenConnection();
                SqlCommand command = connection.createCommand();
                command.CommandText = @"SELECT * FROM api_hr.EMPLOYEE_JSON
                    ORDER BY Id, [Absences.Id]
                    FOR JSON PATH, ROOT('Employees')";
                command.CommandType = CommandType.Text;
                string? json = command.ExecuteScalar()?.ToString();
                Console.WriteLine("\nEMPLOYEES JSON OUTPUT:");
                Console.WriteLine(new string('-', 60));
                Console.WriteLine(json ?? "(no data)");
            }
            catch (Exception ex) { PrikaziGresku(ex, "Get employees JSON"); }
            finally { connection.CloseConnection(); }
        }

        // --------------------------------------------------------
        // 8. MGR VIEW — EMPLOYEES  (api_mgr.EMPLOYEE)
        // --------------------------------------------------------
        public void GetAllEmployeesMgr()
        {
            try
            {
                connection.OpenConnection();
                SqlCommand command = connection.createCommand();
                command.CommandText = "SELECT * FROM api_mgr.EMPLOYEE ORDER BY Id";
                command.CommandType = CommandType.Text;
                using SqlDataReader reader = command.ExecuteReader();

                Console.WriteLine("\nEMPLOYEES (Manager View)");
                Console.WriteLine(new string('-', 90));
                Console.WriteLine(
                    $"{"ID",-5} {"First Name",-15} {"Last Name",-15} {"Employed",-14} {"Salary",12} {"Total Absence Days",10}"
                );
                Console.WriteLine(new string('-', 90));

                while (reader.Read())
                {
                    Console.WriteLine(
                        $"{reader["Id"],-5} {reader["FirstName"],-15} {reader["LastName"],-15} " +
                        $"{FormatDatum(reader["DateOfEmployment"]),-14} {reader["Salary"],12} {reader["TotalDaysAbsence"],10}"
                    );
                }
            }
            catch (Exception ex) { PrikaziGresku(ex, "Get all employees (MGR)"); }
            finally { connection.CloseConnection(); }
        }

        // --------------------------------------------------------
        // 9. MGR VIEW — ABSENCES  (api_mgr.ABSENCE)
        // --------------------------------------------------------
        public void GetAllAbsencesMgr()
        {
            try
            {
                connection.OpenConnection();
                SqlCommand command = connection.createCommand();
                command.CommandText = "SELECT * FROM api_mgr.ABSENCE ORDER BY DateFrom DESC";
                command.CommandType = CommandType.Text;
                using SqlDataReader reader = command.ExecuteReader();

                Console.WriteLine("\nABSENCES (Manager View)");
                Console.WriteLine(new string('-', 100));
                Console.WriteLine(
                    $"{"ID",-5} {"Type",-12} {"From",-14} {"To",-14} {"Days",5} {"Approved",-10} {"Employee",-25}"
                );
                Console.WriteLine(new string('-', 100));

                while (reader.Read())
                {
                    Console.WriteLine(
                        $"{reader["Id"],-5} {reader["AbsenceType"],-12} " +
                        $"{FormatDatum(reader["DateFrom"]),-14} {FormatDatum(reader["DateTo"]),-14} " +
                        $"{reader["DaysAbsence"],5} {(Convert.ToBoolean(reader["IsApproved"]) ? "Yes" : "No"),-10} " +
                        $"{reader["EmployeeFullName"],-25}"
                    );
                }
            }
            catch (Exception ex) { PrikaziGresku(ex, "Get all absences (MGR)"); }
            finally { connection.CloseConnection(); }
        }

        // --------------------------------------------------------
        // 10. SEARCH ABSENCES DYNAMIC  (spec.upr_SearchAbsencesDynamic)
        // --------------------------------------------------------
        public void SearchAbsencesDynamic(int? year, string? absenceType, bool? isApproved)
        {
            try
            {
                connection.OpenConnection();
                SqlCommand command = connection.createCommand();
                command.CommandText = "spec.upr_SearchAbsencesDynamic";
                command.CommandType = CommandType.StoredProcedure;
                command.Parameters.AddWithValue("@year", (object?)year ?? DBNull.Value);
                command.Parameters.AddWithValue("@absenceType", (object?)absenceType ?? DBNull.Value);
                command.Parameters.AddWithValue("@isApproved", (object?)isApproved ?? DBNull.Value);
                using SqlDataReader reader = command.ExecuteReader();

                Console.WriteLine("\nSEARCH RESULTS");
                Console.WriteLine(new string('-', 100));
                Console.WriteLine(
                    $"{"ID",-5} {"Employee",-25} {"Type",-12} {"From",-14} {"To",-14} {"Days",5} {"Approved",-10}"
                );
                Console.WriteLine(new string('-', 100));

                bool any = false;
                while (reader.Read())
                {
                    any = true;
                    Console.WriteLine(
                        $"{reader["AbsenceId"],-5} " +
                        $"{reader["FirstName"] + " " + reader["LastName"],-25} " +
                        $"{reader["AbsenceType"],-12} " +
                        $"{FormatDatum(reader["DateFrom"]),-14} " +
                        $"{FormatDatum(reader["DateTo"]),-14} " +
                        $"{reader["DaysAbsence"],5} " +
                        $"{(Convert.ToBoolean(reader["IsApproved"]) ? "Yes" : "No"),-10}"
                    );
                }
                if (!any) Console.WriteLine("No absences found matching the criteria.");
            }
            catch (Exception ex) { PrikaziGresku(ex, "Search absences dynamic"); }
            finally { connection.CloseConnection(); }
        }

        // --------------------------------------------------------
        // 11. MODIFY ABSENCE XML  (spec.upr_ModifyAbsenceReportXml)
        // --------------------------------------------------------
        public void ModifyAbsenceReportXml(int absenceId, string? noteText, string? durationText)
        {
            try
            {
                connection.OpenConnection();
                connection.BeginTransaction();
                SqlCommand command = connection.createCommand();
                command.CommandText = "spec.upr_ModifyAbsenceReportXml";
                command.CommandType = CommandType.StoredProcedure;
                command.Parameters.AddWithValue("@absenceId", absenceId);
                command.Parameters.AddWithValue("@noteText", (object?)noteText ?? DBNull.Value);
                command.Parameters.AddWithValue("@durationText", (object?)durationText ?? DBNull.Value);
                using SqlDataReader reader = command.ExecuteReader();
                Console.WriteLine("Absence XML successfully updated.");
                if (reader.Read())
                {
                    Console.WriteLine($"Absence ID  : {reader["AbsenceId"]}");
                    Console.WriteLine($"Updated XML : {reader["AbsenceReportXml"]}");
                }
                connection.Commit();
            }
            catch (Exception ex) { connection.RollBack(); PrikaziGresku(ex, "Modify absence XML"); }
            finally { connection.CloseConnection(); }
        }

        // --------------------------------------------------------
        // 12. CALCULATE WORKING DAYS  (spec.fns_CalculateWorkingDays)
        // --------------------------------------------------------
        public void CalculateWorkingDays(DateTime startDate, DateTime endDate)
        {
            try
            {
                connection.OpenConnection();
                SqlCommand command = connection.createCommand();
                command.CommandText = "SELECT spec.fns_CalculateWorkingDays(@startDate, @endDate)";
                command.CommandType = CommandType.Text;
                command.Parameters.AddWithValue("@startDate", startDate.Date);
                command.Parameters.AddWithValue("@endDate", endDate.Date);
                object? result = command.ExecuteScalar();
                Console.WriteLine($"\nWorking days between {startDate:dd.MM.yyyy.} and {endDate:dd.MM.yyyy.}: {result}");
            }
            catch (Exception ex) { PrikaziGresku(ex, "Calculate working days"); }
            finally { connection.CloseConnection(); }
        }
    }
}
