namespace Domen
{
    public class Absence
    {
        public int Id { get; set; }
        public string AbsenceType { get; set; }
        public DateTime DateFrom { get; set; }
        public DateTime DateTo { get; set; }
        public int DaysAbsence { get; set; }
        public bool IsApproved { get; set; }
        public string AbsenceReportXml { get; set; }
        public int EmployeeId { get; set; }
        public string EmployeeFullName { get; set; }

        public override string ToString()
        {
            return $"[{Id}] {AbsenceType} | {DateFrom:yyyy-MM-dd} → {DateTo:yyyy-MM-dd} | Days: {DaysAbsence} | Approved: {IsApproved} | Employee: {EmployeeFullName}";
        }
    }
}