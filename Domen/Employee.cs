namespace Domen
{
    public class Employee
    {
        public int Id { get; set; }
        public string FirstName { get; set; }
        public string LastName { get; set; }
        public DateTime DateOfEmployment { get; set; }
        public decimal Salary { get; set; }
        public int TotalDaysAbsence { get; set; }

        public override string ToString()
        {
            return $"[{Id}] {FirstName} {LastName} | Employed: {DateOfEmployment:yyyy-MM-dd} | Salary: {Salary:N2} | Total Absence Days: {TotalDaysAbsence}";
        }
    }
}