/* Read one key at a time. Keep editing, history and completion in Lua. */
#include "Terminal.h"
#include <lauxlib.h>
#include <stdio.h>
#include <stdlib.h>
#ifdef _WIN32
#include <windows.h>
#include <io.h>
#include <conio.h>
#include <direct.h>
#define isatty _isatty
#define chdir _chdir
#else
#include <unistd.h>
#include <termios.h>
#include <poll.h>
#endif

static int cwd(lua_State *L) {
    char path[32768];
#ifdef _WIN32
    wchar_t wide[32768];
    if (!_wgetcwd(wide,32768) || !WideCharToMultiByte(CP_UTF8,0,wide,-1,path,sizeof path,NULL,NULL))
#else
    if (!getcwd(path,sizeof path))
#endif
        return luaL_error(L,"Cannot read working directory");
    lua_pushstring(L,path); return 1;
}
static int change(lua_State *L) {
    const char *path=luaL_checkstring(L,1);
#ifdef _WIN32
    wchar_t wide[32768];
    if (!MultiByteToWideChar(CP_UTF8,MB_ERR_INVALID_CHARS,path,-1,wide,32768) || _wchdir(wide))
#else
    if (chdir(path))
#endif
        return luaL_error(L,"Cannot enter %s",path);
    return 0;
}

/* Resolve existing paths through junctions and symbolic links, including the
   game root itself. Return a comparison key, never a user-facing path. */
static int canonical(lua_State *L) {
    const char *path=luaL_checkstring(L,1);
#ifdef _WIN32
    wchar_t wide[32768];
    if (!MultiByteToWideChar(CP_UTF8,MB_ERR_INVALID_CHARS,path,-1,wide,32768)) return 0;
    HANDLE h=CreateFileW(wide,0,FILE_SHARE_READ|FILE_SHARE_WRITE|FILE_SHARE_DELETE,
                         NULL,OPEN_EXISTING,FILE_FLAG_BACKUP_SEMANTICS,NULL);
    if (h==INVALID_HANDLE_VALUE) return 0;
    DWORD n=GetFinalPathNameByHandleW(h,wide,32768,FILE_NAME_NORMALIZED|VOLUME_NAME_DOS);
    CloseHandle(h);
    if (!n || n>=32768) return 0;
    for (DWORD i=0;i<n;i++) if (wide[i]==L'\\') wide[i]=L'/';
    char result[32768*3];
    int size=WideCharToMultiByte(CP_UTF8,0,wide,(int)n,result,sizeof result,NULL,NULL);
    if (!size) return 0;
    lua_pushlstring(L,result,(size_t)size);
#else
    char *result=realpath(path,NULL);
    if (!result) return 0;
    lua_pushstring(L,result);
    free(result);
#endif
    return 1;
}

static int key(lua_State *L) {
    int c;
#ifdef _WIN32
    c=_getwch();
    if (c==0 || c==224) {
        c=_getwch();
        c=c==72?-1:c==80?-2:c==75?-3:c==77?-4:c==83?-5:c==71?-6:c==79?-7:0;
    }
#else
    struct termios saved,raw;
    if (tcgetattr(0,&saved)) return luaL_error(L,"Cannot read terminal");
    raw=saved; raw.c_lflag &= ~(ICANON|ECHO|ISIG);
    raw.c_cc[VMIN]=1; raw.c_cc[VTIME]=0;
    if (tcsetattr(0,TCSANOW,&raw)) return luaL_error(L,"Cannot enter edit mode");
    unsigned char b;
    c=read(0,&b,1)==1?b:4;
    if (c==27) {
        struct pollfd input={0,POLLIN,0};
        c=0;
        if (poll(&input,1,80)>0 && read(0,&b,1)==1 && b=='[' &&
            poll(&input,1,80)>0 && read(0,&b,1)==1) {
            c=b=='A'?-1:b=='B'?-2:b=='D'?-3:b=='C'?-4:b=='H'?-6:b=='F'?-7:0;
            if (b=='3' && poll(&input,1,80)>0 && read(0,&b,1)==1 && b=='~') c=-5;
        }
    } else if (c>=194 && c<=244) {
        int extra=c<224?1:c<240?2:3;
        c &= 127>>(extra+1);
        while(extra-- && read(0,&b,1)==1) c=(c<<6)|(b&63);
    }
    tcsetattr(0,TCSANOW,&saved);
#endif
    lua_pushinteger(L,c);return 1;
}
void terminal_register(lua_State *L) {
    int tty=isatty(0)&&isatty(1);
#ifdef _WIN32
    DWORD flags; HANDLE out=GetStdHandle(STD_OUTPUT_HANDLE);
    if (tty) tty=GetConsoleMode(out,&flags) && SetConsoleMode(out,flags|ENABLE_VIRTUAL_TERMINAL_PROCESSING);
#endif
    lua_pushboolean(L,tty);lua_setglobal(L,"interactive");
    lua_register(L,"canonicalPath",canonical);
    lua_register(L,"readKey",key);
    lua_register(L,"workingDirectory",cwd);
    lua_register(L,"changeDirectory",change);
}
