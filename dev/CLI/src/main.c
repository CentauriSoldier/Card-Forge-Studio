/* Console entry. Resolve Studio relative to the installed binary, never the caller's cwd. */
#include "Terminal.h"
#include <lauxlib.h>
#include <lualib.h>
#include <stdio.h>
#include <string.h>
#include <stdlib.h>
#include "embedded.h"
#ifdef _WIN32
#include <windows.h>
#include <wchar.h>
static char *utf8(const wchar_t *s) {
    int size = WideCharToMultiByte(CP_UTF8,0,s,-1,NULL,0,NULL,NULL);
    char *out = size ? malloc(size) : NULL;
    if (!out || !WideCharToMultiByte(CP_UTF8,0,s,-1,out,size,NULL,NULL)) exit(1);
    return out;
}
#else
#include <unistd.h>
#include <limits.h>
#ifdef __APPLE__
#include <mach-o/dyld.h>
#endif
#endif

static int run(int argc, char **argv, char *root) {
    for (int i=0;i<3;i++) {
        char *slash=strrchr(root,'/');
        if (!slash) return 1;
        *slash=0;
    }
    lua_State *L=luaL_newstate();
    if (!L) return 1;
    luaL_openlibs(L);
    terminal_register(L);
    lua_getglobal(L,"package");
    lua_getfield(L,-1,"preload");
    if (luaL_loadbuffer(L,(const char*)Commands,sizeof Commands-1,"@Commands.lua")) goto fail;
    lua_setfield(L,-2,"CFSCLI.Commands");
    if (luaL_loadbuffer(L,(const char*)Export,sizeof Export-1,"@Export.lua")) goto fail;
    lua_setfield(L,-2,"CFSCLI.Export");
    lua_pop(L,2);
    if (luaL_loadbuffer(L,(const char*)CLI,sizeof CLI-1,"@CLI.lua")) goto fail;
    lua_pushstring(L,root);
    lua_pushliteral(L,CFS_OS);
    lua_createtable(L,argc-1,0);
    for (int i=1;i<argc;i++) { lua_pushstring(L,argv[i]); lua_rawseti(L,-2,i); }
    if (lua_pcall(L,3,1,0)) goto fail;
    int status=(int)lua_tointeger(L,-1);
    lua_close(L);
    return status;
fail:
    fprintf(stderr,"cfs: %s\n",lua_tostring(L,-1));
    lua_close(L);
    return 1;
}
#ifdef _WIN32
int wmain(int argc,wchar_t **wide) {
    wchar_t path[32768], dll[32768];
    DWORD n=GetModuleFileNameW(NULL,path,32768);
    if (!n || n>=32768) return 1;
    char *root=utf8(path);
    for(char *c=root;*c;c++) if (*c=='\\') *c='/';
    for(int i=0;i<3;i++) {
        wchar_t *slash=wcsrchr(path,L'\\');
        if (!slash) return 1;
        *slash=0;
    }
    if (wcscat_s(path,32768,L"\\Bin\\WIN") || !SetDllDirectoryW(path) ||
        swprintf_s(dll,32768,L"%ls\\lua54.dll",path)<0 || !LoadLibraryW(dll)) {
        fputs("cfs: Studio's Bin/WIN runtime is required.\n",stderr); return 1;
    }
    char **argv=calloc(argc,sizeof *argv);
    if (!argv) return 1;
    for(int i=0;i<argc;i++) argv[i]=utf8(wide[i]);
    int status=run(argc,argv,root);
    for(int i=0;i<argc;i++) free(argv[i]);
    free(argv); free(root);
    return status;
}
#else
int main(int argc,char **argv) {
    char root[PATH_MAX];
#ifdef __APPLE__
    char path[PATH_MAX]; uint32_t len=sizeof path;
    if (_NSGetExecutablePath(path,&len) || !realpath(path,root)) return 1;
#else
    if (!realpath("/proc/self/exe",root)) return 1;

#endif
    return run(argc,argv,root);
}
#endif
