using System.Globalization;
using System.Text;
using Baza;
using Domen;

namespace Main
{
    internal class Program
    {
        // --------------------------------------------------------
        // INPUT HELPERS
        // --------------------------------------------------------

        static DateTime ReadDate(string label)
        {
            while (true)
            {
                Console.Write($"{label} (dd.MM.yyyy.): ");
                string input = Console.ReadLine() ?? "";
                if (DateTime.TryParseExact(input, "dd.MM.yyyy.",
                        CultureInfo.InvariantCulture, DateTimeStyles.None, out DateTime result))
                    return result;
                Console.WriteLine("Invalid date format. Please try again.");
            }
        }

        static string Read(string label)
        {
            Console.Write($"{label}: ");
            return Console.ReadLine() ?? "";
        }

        static string? ReadOptional(string label)
        {
            Console.Write($"{label} (ENTER to skip): ");
            string val = Console.ReadLine() ?? "";
            return val == "" ? null : val;
        }

        static bool ReadYesNo(string label)
        {
            while (true)
            {
                Console.Write($"{label} (y/n): ");
                string val = (Console.ReadLine() ?? "").Trim().ToLower();
                if (val == "y" || val == "yes") return true;
                if (val == "n" || val == "no") return false;
                Console.WriteLine("Please enter y or n.");
            }
        }

        static string ReadAbsenceType()
        {
            while (true)
            {
                Console.Write("Absence type (Annual / SickLeave / Official): ");
                string val = (Console.ReadLine() ?? "").Trim();
                if (val == "Annual" || val == "SickLeave" || val == "Official")
                    return val;
                Console.WriteLine("Invalid type. Must be exactly: Annual, SickLeave or Official.");
            }
        }

        static string BuildXml(string title, string? note = null, string? duration = null)
        {
            string xml = $"<report><title>{title}</title>";
            if (!string.IsNullOrWhiteSpace(note)) xml += $"<note>{note}</note>";
            if (!string.IsNullOrWhiteSpace(duration)) xml += $"<duration>{duration}</duration>";
            xml += "</report>";
            return xml;
        }

        // --------------------------------------------------------
        // ROLE STATE
        // --------------------------------------------------------

        static string currentRole = "HR";   // "HR" or "MGR"

        static void Pause()
        {
            Console.WriteLine();
            Console.Write("Press ENTER to continue...");
            Console.ReadLine();
            Console.WriteLine();
        }

        // --------------------------------------------------------
        // MENUS
        // --------------------------------------------------------

        static void ShowMenuHR()
        {
            Console.WriteLine("\n===============================================");
            Console.WriteLine("  EMPLOYEE ABSENCES - HR Application");
            Console.WriteLine($"  Active role: [{currentRole}]");
            Console.WriteLine("===============================================");
            Console.WriteLine(" --- VIEW ---");
            Console.WriteLine("  1. Show all employees");
            Console.WriteLine("  2. Show all absences");
            Console.WriteLine("  3. Show absences for one employee");
            Console.WriteLine("  4. Show employees (JSON format)");
            Console.WriteLine(" --- ABSENCE MANAGEMENT ---");
            Console.WriteLine("  5. Insert new absence");
            Console.WriteLine("  6. Update absence");
            Console.WriteLine("  7. Delete absence");
            Console.WriteLine(" --- ADVANCED ---");
            Console.WriteLine(" 10. Search absences (dynamic filter)");
            Console.WriteLine(" 11. Modify absence XML report");
            Console.WriteLine(" 12. Calculate working days");
            Console.WriteLine(" --- OTHER ---");
            Console.WriteLine("  8. Switch role");
            Console.WriteLine(" 99. Run demo");
            Console.WriteLine("  0. Exit");
            Console.WriteLine("===============================================");
            Console.Write("Your choice: ");
        }

        static void ShowMenuMGR()
        {
            Console.WriteLine("\n===============================================");
            Console.WriteLine("  EMPLOYEE ABSENCES - Manager Application");
            Console.WriteLine($"  Active role: [{currentRole}]");
            Console.WriteLine("===============================================");
            Console.WriteLine(" --- VIEW (read only) ---");
            Console.WriteLine("  1. Show all employees");
            Console.WriteLine("  2. Show all absences");
            Console.WriteLine(" --- OTHER ---");
            Console.WriteLine("  8. Switch role");
            Console.WriteLine("  0. Exit");
            Console.WriteLine("===============================================");
            Console.Write("Your choice: ");
        }

        // --------------------------------------------------------
        // MAIN
        // --------------------------------------------------------

        static void Main(string[] args)
        {
            Console.OutputEncoding = Encoding.UTF8;

            try
            {
                while (true)
                {
                    if (currentRole == "HR")
                        ShowMenuHR();
                    else
                        ShowMenuMGR();

                    string choice = Console.ReadLine() ?? "";
                    Console.WriteLine();

                    if (choice == "0") return;

                    // MGR only has options 1, 2, 8
                    if (currentRole == "MGR" && choice != "1" && choice != "2" && choice != "8")
                    {
                        Console.WriteLine("[Access denied] The Manager role does not have permission for this operation.");
                        continue;
                    }

                    switch (choice)
                    {
                        // ---- VIEW ----

                        case "1":
                            if (currentRole == "HR")
                                DBBroker.Instance.GetAllEmployees();
                            else
                                DBBroker.Instance.GetAllEmployeesMgr();
                            break;

                        case "2":
                            if (currentRole == "HR")
                                DBBroker.Instance.GetAllAbsences();
                            else
                                DBBroker.Instance.GetAllAbsencesMgr();
                            break;

                        case "3":
                            {
                                int empId = int.Parse(Read("Employee ID"));
                                DBBroker.Instance.GetEmployeeAbsences(empId);
                                break;
                            }

                        case "4":
                            DBBroker.Instance.GetEmployeesJson();
                            break;

                        // ---- ABSENCE MANAGEMENT (HR only) ----

                        case "5":
                            {
                                int empId = int.Parse(Read("Employee ID"));
                                string type = ReadAbsenceType();
                                DateTime dateFrom = ReadDate("Date from");
                                DateTime dateTo = ReadDate("Date to");
                                bool approved = ReadYesNo("Approved");
                                string title = Read("Report title");
                                string? note = ReadOptional("Report note");
                                string? duration = ReadOptional("Report duration");
                                string xml = BuildXml(title, note, duration);

                                DBBroker.Instance.InsertAbsence(empId, type, dateFrom, dateTo, approved, xml);
                                break;
                            }

                        case "6":
                            {
                                int absId = int.Parse(Read("Absence ID to update"));
                                string type = ReadAbsenceType();
                                DateTime dateFrom = ReadDate("New date from");
                                DateTime dateTo = ReadDate("New date to");
                                bool approved = ReadYesNo("Approved");
                                string title = Read("Report title");
                                string? note = ReadOptional("Report note");
                                string? duration = ReadOptional("Report duration");
                                string xml = BuildXml(title, note, duration);

                                DBBroker.Instance.UpdateAbsence(absId, type, dateFrom, dateTo, approved, xml);
                                break;
                            }

                        case "7":
                            {
                                int absId = int.Parse(Read("Absence ID to delete"));
                                DBBroker.Instance.DeleteAbsence(absId);
                                break;
                            }
                        case "10":
                            {
                                Console.WriteLine("Leave blank and press ENTER to skip any filter.");
                                string yearStr = Read("Year (e.g. 2025)");
                                int? year = yearStr == "" ? null : int.Parse(yearStr);

                                string typeStr = Read("Absence type (Annual / SickLeave / Official)");
                                string? absenceType = typeStr == "" ? null : typeStr;

                                string approvedStr = Read("Approved? (y/n)");
                                bool? isApproved = approvedStr == "" ? null :
                                                   approvedStr.ToLower() == "y" ? true : false;

                                DBBroker.Instance.SearchAbsencesDynamic(year, absenceType, isApproved);
                                break;
                            }

                        case "11":
                            {
                                int absId = int.Parse(Read("Absence ID to modify"));
                                string? note = ReadOptional("New note text");
                                string? duration = ReadOptional("New duration text");
                                DBBroker.Instance.ModifyAbsenceReportXml(absId, note, duration);
                                break;
                            }

                        case "12":
                            {
                                DateTime startDate = ReadDate("Start date");
                                DateTime endDate = ReadDate("End date");
                                DBBroker.Instance.CalculateWorkingDays(startDate, endDate);
                                break;
                            }

                        // ---- ROLE SWITCH ----

                        case "8":
                            {
                                Console.WriteLine($"Current role: [{currentRole}]");
                                Console.WriteLine("Select new role:");
                                Console.WriteLine("  1. HR   (full access)");
                                Console.WriteLine("  2. MGR  (read only)");
                                Console.Write("Your choice: ");
                                string roleChoice = Console.ReadLine() ?? "";
                                currentRole = roleChoice switch
                                {
                                    "1" => "HR",
                                    "2" => "MGR",
                                    _ => currentRole
                                };
                                Console.WriteLine($"Active role changed to: [{currentRole}]");
                                break;
                            }

                        // ---- DEMO ----

                        case "99":
                            RunDemo();
                            break;

                        default:
                            Console.WriteLine("Unknown option. Please try again.");
                            break;
                    }
                }
            }
            catch (Exception ex)
            {
                Console.WriteLine("An error occurred: " + ex.Message);
            }
        }

        // --------------------------------------------------------
        // DEMO
        // --------------------------------------------------------

        static void RunDemo()
        {
            Console.WriteLine("\n====================================================================");
            Console.WriteLine("  AUTOMATIC DEMO - Key functionalities");
            Console.WriteLine("====================================================================");

            // 1. Show all employees
            Console.WriteLine("\n>>> DEMO 1: Show all employees (api_hr.EMPLOYEE view)");
            Console.WriteLine(new string('=', 60));
            DBBroker.Instance.GetAllEmployees();
            Pause();

            // 2. Show all absences
            Console.WriteLine(">>> DEMO 2: Show all absences (api_hr.ABSENCE view)");
            Console.WriteLine(new string('=', 60));
            DBBroker.Instance.GetAllAbsences();
            Pause();

            // 3. Absences for one employee
            Console.WriteLine(">>> DEMO 3: Absences for employee ID=1 (spec.fnt_EmployeeAbsences TVF)");
            Console.WriteLine(new string('=', 60));
            DBBroker.Instance.GetEmployeeAbsences(1);
            Pause();

            // 4. JSON output
            Console.WriteLine(">>> DEMO 4: Employees with nested absences in JSON (api_hr.EMPLOYEE_JSON)");
            Console.WriteLine(new string('=', 60));
            DBBroker.Instance.GetEmployeesJson();
            Pause();

            // 5. Insert a new absence
            Console.WriteLine(">>> DEMO 5: Insert new absence for employee ID=2 (api_hr.InsertAbsence)");
            Console.WriteLine(new string('=', 60));
            DBBroker.Instance.InsertAbsence(
                employeeId: 2,
                absenceType: "SickLeave",
                dateFrom: new DateTime(2026, 3, 1),
                dateTo: new DateTime(2026, 3, 5),
                isApproved: false,
                xmlReport: BuildXml("Demo sick leave", "Inserted by demo", null)
            );
            DBBroker.Instance.GetEmployeeAbsences(2);
            Pause();

            // 6. Error case: bad dates
            Console.WriteLine(">>> DEMO 6: Error handling - DateFrom >= DateTo (expect error)");
            Console.WriteLine(new string('=', 60));
            DBBroker.Instance.InsertAbsence(
                employeeId: 1,
                absenceType: "Annual",
                dateFrom: new DateTime(2026, 5, 10),
                dateTo: new DateTime(2026, 5, 1),
                isApproved: true,
                xmlReport: BuildXml("Bad dates test")
            );
            Pause();

            // 7. Error case: invalid absence type
            Console.WriteLine(">>> DEMO 7: Error handling - invalid AbsenceType (expect error)");
            Console.WriteLine(new string('=', 60));
            DBBroker.Instance.InsertAbsence(
                employeeId: 1,
                absenceType: "Vacation",
                dateFrom: new DateTime(2026, 6, 1),
                dateTo: new DateTime(2026, 6, 5),
                isApproved: true,
                xmlReport: BuildXml("Invalid type test")
            );
            Pause();

            // 8. MGR read-only view
            Console.WriteLine(">>> DEMO 8: Manager read-only view (api_mgr.EMPLOYEE + api_mgr.ABSENCE)");
            Console.WriteLine(new string('=', 60));
            DBBroker.Instance.GetAllEmployeesMgr();
            Console.WriteLine();
            DBBroker.Instance.GetAllAbsencesMgr();
            Pause();

            Console.WriteLine("\n====================================================================");
            Console.WriteLine("  DEMO COMPLETE");
            Console.WriteLine("====================================================================");
        }
    }
}