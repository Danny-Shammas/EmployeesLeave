# EmployeesLeave - Zaposleni i Odsustva

University project for the course **Data Repository Programming** (Programiranje repozitorijuma podataka).

## Description
Employee absence management system built on Microsoft SQL Server with a layered architecture and two C# console applications.

## Technologies
- Microsoft SQL Server 2017
- T-SQL (stored procedures, triggers, views, functions)
- XML / XSD Schema Collection
- CLR integration (C# scalar function + DML trigger)
- C# (.NET Framework 4.8)

## Structure
- `SQL/` — 7 SQL scripts (run in order Step1 → Step7)
- `DBBroker/` — data access layer (DBConnection, DBBroker)
- `Domen/` — domain model (Employee, Absence, AbsenceType)
- `Main/` — console application entry point
- `ZaposleniOdsustvaCLR/` — CLR assembly (FnsWorkingDays, TrgLogAbsenceCLR)

## How to run
1. Run SQL scripts Step1 through Step7 against a SQL Server instance
2. Build ZaposleniOdsustvaCLR in Release mode
3. Run Step7_CLR_Registration.sql to register the CLR assembly
4. Build and run the main console application
