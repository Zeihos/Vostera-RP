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
    if (cache_get_row_count() != 1
        || cache_get_value_name_int(0, "wallet") != 0
        || cache_get_value_name_int(0, "completed_jobs") != 0)
    {
        print("VOSTERA-DBPROBE:FAIL unexpected-result");
        return 1;
    }
    print("VOSTERA-DBPROBE:PASS prepared-select");

    // Only a disposable CI account. This constant is NOT a real credential.
    if (!mysql_hash_password("VOSTERA_CI_ONLY_Ag2_2026", "VosteraHashCreated"))
        print("VOSTERA-AUTHPROBE:FAIL hash-submit");
    return 1;
}

// The plugin hashes asynchronously. No plaintext password enters a SQL query.
// A real game's player callbacks will also require session generation checks.
forward VosteraHashCreated(const hash[]);
public VosteraHashCreated(const hash[])
{
    if (strfind(hash, "$argon2id$", true) != 0)
    {
        print("VOSTERA-AUTHPROBE:FAIL not-argon2id");
        return 1;
    }
    new stmt = mysql_stmt_new(g_DB,
        "UPDATE vostera_accounts SET password_hash = ? WHERE id = ?");
    if (!stmt)
    {
        print("VOSTERA-AUTHPROBE:FAIL update-statement");
        return 1;
    }
    new bool:ok = mysql_stmt_bind_str(stmt, hash);
    if (ok) ok = mysql_stmt_bind_int(stmt, 1);
    if (ok) ok = mysql_stmt_execute(stmt, "VosteraHashStored");
    mysql_stmt_close(stmt);
    if (!ok) print("VOSTERA-AUTHPROBE:FAIL hash-write");
    return 1;
}

forward VosteraHashStored();
public VosteraHashStored()
{
    new stmt = mysql_stmt_new(g_DB,
        "SELECT password_hash FROM vostera_accounts WHERE id = ?");
    if (!stmt)
    {
        print("VOSTERA-AUTHPROBE:FAIL select-statement");
        return 1;
    }
    new bool:ok = mysql_stmt_bind_int(stmt, 1);
    if (ok) ok = mysql_stmt_execute(stmt, "VosteraHashLoaded");
    mysql_stmt_close(stmt);
    if (!ok) print("VOSTERA-AUTHPROBE:FAIL hash-read");
    return 1;
}

forward VosteraHashLoaded();
public VosteraHashLoaded()
{
    if (cache_get_row_count() != 1)
    {
        print("VOSTERA-AUTHPROBE:FAIL no-stored-hash");
        return 1;
    }
    new stored[256];
    if (!cache_get_value_name(0, "password_hash", stored)
        || strfind(stored, "$argon2id$", true) != 0)
    {
        print("VOSTERA-AUTHPROBE:FAIL bad-stored-hash");
        return 1;
    }
    if (!mysql_verify_password("VOSTERA_CI_ONLY_Ag2_2026",
            stored, "VosteraValidPassword"))
        print("VOSTERA-AUTHPROBE:FAIL verify-submit");
    return 1;
}

forward VosteraValidPassword(bool:success);
public VosteraValidPassword(bool:success)
{
    if (!success)
    {
        print("VOSTERA-AUTHPROBE:FAIL correct-password-rejected");
        return 1;
    }
    // Test-only known PHC string. No real player data or secrets involved.
    new stmt = mysql_stmt_new(g_DB,
        "SELECT password_hash FROM vostera_accounts WHERE id = ?");
    if (!stmt)
    {
        print("VOSTERA-AUTHPROBE:FAIL negative-select");
        return 1;
    }
    new bool:ok = mysql_stmt_bind_int(stmt, 1);
    if (ok) ok = mysql_stmt_execute(stmt, "VosteraVerifyWrongPassword");
    mysql_stmt_close(stmt);
    if (!ok) print("VOSTERA-AUTHPROBE:FAIL negative-read");
    return 1;
}

forward VosteraVerifyWrongPassword();
public VosteraVerifyWrongPassword()
{
    if (cache_get_row_count() != 1)
    {
        print("VOSTERA-AUTHPROBE:FAIL negative-no-hash");
        return 1;
    }
    new stored[256];
    if (!cache_get_value_name(0, "password_hash", stored))
    {
        print("VOSTERA-AUTHPROBE:FAIL negative-hash-read");
        return 1;
    }
    if (!mysql_verify_password("definitely-not-the-ci-password",
            stored, "VosteraInvalidPassword"))
        print("VOSTERA-AUTHPROBE:FAIL negative-verify-submit");
    return 1;
}

forward VosteraInvalidPassword(bool:success);
public VosteraInvalidPassword(bool:success)
{
    if (success)
        print("VOSTERA-AUTHPROBE:FAIL wrong-password-accepted");
    else
        print("VOSTERA-AUTHPROBE:PASS argon2id-hash-store-positive-negative");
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
