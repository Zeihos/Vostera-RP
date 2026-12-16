// VOSTERA | independent MariaDB connectivity probe, not a player gamemode.
#include <open.mp>
#include <mysql_samp>
new g_DB = 0;

main() { print("VOSTERA-DBPROBE:START"); }

public OnGameModeInit()
{
    SetGameModeText("VOSTERA | DB Probe");
    new opts = mysql_options_new();
    if (!opts)
    {
        print("VOSTERA-DBPROBE:FAIL options");
        return 1;
    }
    mysql_options_set_int(opts, MYSQL_OPT_CONNECT_TIMEOUT, 5);
    mysql_options_set_int(opts, MYSQL_OPT_POOL_SIZE, 2);
    g_DB = mysql_connect_file("mysql.ini", opts);
    if (!g_DB)
    {
        print("VOSTERA-DBPROBE:FAIL connection");
        return 1;
    }
    print("VOSTERA-DBPROBE:CONNECTED");
    new stmt = mysql_stmt_new(g_DB,
        "SELECT wallet, completed_jobs FROM vostera_progress WHERE account_id = ?");
    if (!stmt)
    {
        print("VOSTERA-DBPROBE:FAIL statement");
        return 1;
    }
    if (!mysql_stmt_bind_int(stmt, 1)
        || !mysql_stmt_execute(stmt, "VosteraProbeResult"))
    {
        print("VOSTERA-DBPROBE:FAIL bind-or-execute");
        mysql_stmt_close(stmt);
        return 1;
    }
    mysql_stmt_close(stmt);
    return 1;
}
forward VosteraProbeResult();
public VosteraProbeResult()
{
    if (cache_get_row_count() == 1
        && cache_get_value_name_int(0, "wallet") == 0
        && cache_get_value_name_int(0, "completed_jobs") == 0)
        print("VOSTERA-DBPROBE:PASS prepared-select");
    else
        print("VOSTERA-DBPROBE:FAIL unexpected-result");
    return 1;
}
public OnQueryError(errorid, const error[], const callback[], const query[], connId)
{
    // Do not expose SQL text, account records or credentials in console output.
    printf("VOSTERA-DBPROBE:FAIL sql-error %d", errorid);
    return 1;
}
public OnGameModeExit()
{
    if (g_DB) mysql_close(g_DB);
    return 1;
}
