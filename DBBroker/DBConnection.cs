using System;
using System.Collections.Generic;
using System.Data.SqlTypes;
using System.Linq;
using System.Text;
using System.Threading.Tasks;
using Microsoft.Data.SqlClient;

namespace Baza
{
    public class DBConnection
    {
        SqlConnection connection = new SqlConnection("Data Source=localhost;Initial Catalog=ZaposleniOdsustva;Integrated Security=True;Connection Timeout=5;Encrypt=False;Trust Server Certificate=True;"); SqlTransaction transaction;

        public void RollBack()
        {
            transaction.Rollback();
        }

        public void Commit()
        {
            transaction.Commit();
        }

        public void BeginTransaction()
        {
            transaction= connection.BeginTransaction();
        }

        public void CloseConnection()
        {
            if(connection.State != System.Data.ConnectionState.Closed)
                connection.Close();
        }

        public void OpenConnection()
        {
            if(connection.State!= System.Data.ConnectionState.Open)
                connection.Open();
        }

        public SqlCommand createCommand()
        {
            if (transaction != null)
                return new SqlCommand("", connection, transaction);
            else
                return new SqlCommand("", connection);
        }
    }
}
