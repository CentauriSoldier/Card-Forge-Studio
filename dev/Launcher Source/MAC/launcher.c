#define _XOPEN_SOURCE 700
#include <libgen.h>
#include <mach-o/dyld.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <lua.h>
#include <lauxlib.h>
#include <lualib.h>

typedef struct LauncherConstant
{
    const char *name;
    const char *value;
} LauncherConstant;

/* Edit this collection, then rebuild. The injection loop handles every entry. */
static const LauncherConstant LAUNCHER_CONSTANTS[] = {
    {"APP_CFG",             "Card Forge Studio.cfg"},
    {"APP_GITHUB",          "https://github.com/CentauriSoldier/Card-Forge-Studio"},
    {"APP_PATREON",         "https://www.patreon.com/CentauriSoldier"},
    {"APP_WEBSITE",         "https://www.cardforge.studio/"},
    {"APP_NAME",            "Card Forge Studio"},
    {"APP_MAJOR_VERSION",   "v0."},
    {"APP_BUILD_VERSION",   ".alpha"},
};

int main(int argc, char **argv)
{
    static const char bootstrap[] =
        "local path, protected = ...;\n"
        "protected.APP_PATH = path;\n"
        "local meta = {};\n"
        "meta.__index = function(t, key) return protected[key] end;\n"
        "meta.__newindex = function(t, key, value)\n"
        "    if protected[key] ~= nil then error(\"Attempt to overwrite protected item \"..key..\".\", 2) end\n"
        "    rawset(t, key, value);\n"
        "end;\n"
        "setmetatable(_G, meta);\n"
        "package.cpath = path..\"/Bin/MAC/?.so;\"..package.cpath;\n"
        "local wx = require(\"wx\");\n"
        "wx.wxGetApp():SetAppName(protected.APP_NAME);\n"
        "\n"
        "local pAppData = wx.wxStandardPaths.Get():GetUserLocalDataDir();\n"
        "local oQuiet   = wx.wxLogNull();\n"
        "local bAccess  = false;\n"
        "\n"
        "if (pAppData ~= \"\" and (wx.wxDirExists(pAppData) or wx.wxFileName.Mkdir(pAppData, 511, wx.wxPATH_MKDIR_FULL))) then\n"
        "    local oDirectory = wx.wxDir(pAppData);\n"
        "    local oProbe     = wx.wxFile();\n"
        "    local pProbe     = wx.wxFileName.CreateTempFileName(pAppData..\"/cfs-access-\", oProbe);\n"
        "\n"
        "    bAccess = oDirectory:IsOpened() and pProbe ~= \"\" and oProbe:IsOpened();\n"
        "\n"
        "    oProbe:Close();\n"
        "    oProbe:delete();\n"
        "    oDirectory:delete();\n"
        "\n"
        "    if (pProbe ~= \"\") then\n"
        "        bAccess = wx.wxRemoveFile(pProbe) and bAccess;\n"
        "    end\n"
        "end\n"
        "\n"
        "oQuiet:delete();\n"
        "\n"
        "assert(bAccess, \"Card Forge Studio must terminate because its application data folder cannot be accessed for reading and writing. Check your folder permissions and available storage. Folder: \"..(pAppData ~= \"\" and pAppData or \"unavailable\"));\n"
        "protected._AppDataLocal = pAppData;\n"
        "\n"
        "\n";

    uint32_t size = 0;
    _NSGetExecutablePath(NULL, &size);
    char *buffer = malloc(size);
    if (buffer == NULL || _NSGetExecutablePath(buffer, &size) != 0)
    {
        free(buffer);
        fputs("Cannot locate the Card Forge Studio executable.\n", stderr);
        return EXIT_FAILURE;
    }
    char *executable = realpath(buffer, NULL);
    free(buffer);
    if (executable == NULL)
    {
        perror("Cannot resolve the Card Forge Studio executable");
        return EXIT_FAILURE;
    }

    /* The shared application is beside the bundle, not inside Contents. */
    char *root = dirname(executable);
    root = dirname(root); /* Contents */
    root = dirname(root); /* Card Forge Studio.app */
    root = dirname(root); /* Shared application folder */
    if (chdir(root) != 0)
    {
        perror("Cannot enter the Card Forge Studio directory");
        free(executable);
        return EXIT_FAILURE;
    }

    lua_State *state = luaL_newstate();
    if (state == NULL)
    {
        fputs("Cannot create the Lua environment.\n", stderr);
        free(executable);
        return EXIT_FAILURE;
    }

    luaL_openlibs(state);
    int status = luaL_loadstring(state, bootstrap);
    if (status == LUA_OK)
    {
        lua_pushstring(state, root);
        lua_newtable(state);
        for (size_t index = 0; index < sizeof(LAUNCHER_CONSTANTS) / sizeof(LAUNCHER_CONSTANTS[0]); ++index)
        {
            lua_pushstring(state, LAUNCHER_CONSTANTS[index].value);
            lua_setfield(state, -2, LAUNCHER_CONSTANTS[index].name);
        }
        status = lua_pcall(state, 2, 0, 0);
    }

    if (status == LUA_OK)
    {
        const char *script = lua_pushfstring(state, "%s/Scripts/init.lua", root);
        lua_createtable(state, argc - 1, 1);
        lua_pushstring(state, script);
        lua_rawseti(state, -2, 0);
        for (int index = 1; index < argc; ++index)
        {
            lua_pushstring(state, argv[index]);
            lua_rawseti(state, -2, index);
        }
        lua_setglobal(state, "arg");
        status = luaL_loadfile(state, script);
        if (status == LUA_OK)
            status = lua_pcall(state, 0, 0, 0);
    }

    if (status != LUA_OK)
    {
        const char *message = lua_tostring(state, -1);
        fprintf(stderr, "%s\n", message ? message : "Lua startup failed.");
    }
    lua_close(state);
    free(executable);
    return status == LUA_OK ? EXIT_SUCCESS : EXIT_FAILURE;
}
