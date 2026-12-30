#include <util.h>
#include <unistd.h>
#include <stdlib.h>
#include <signal.h>
#include <string.h>
#include <limits.h>
#include <stdio.h>
#include <sys/ioctl.h>
#include "pty.h"

int start_shell(const char *shell,const char *startup,const char *folder,const char *nonce,int *master) {
    struct winsize size = {24,80,0,0};
    // Prepare environment before fork, only async-signal-safe calls in child.
    const char *old = getenv("PYTHONSTARTUP");
    if (old) setenv("AWESOME_PREVIOUS",old,1);
    setenv("PYTHONSTARTUP",startup,1);
    setenv("AWESOME_DIR",folder,1);
    setenv("AWESOME_NONCE",nonce,1);
    setenv("PYTHON_BASIC_REPL","1",1);
    setenv("TERM","xterm-256color",1);
    setenv("COLORTERM","truecolor",1);
    if (!getenv("LANG")) setenv("LANG","en_US.UTF-8",1);
    const char *base = strrchr(shell, '/');
    if (!strcmp(base ? base+1 : shell, "zsh")) {
        const char *original = getenv("ZDOTDIR");
        if (original) setenv("AWESOME_ORIGINAL_ZDOTDIR", original, 1);
        char dir[PATH_MAX];
        snprintf(dir, sizeof(dir), "%.*s/zsh", (int)(strrchr(startup, '/')-startup), startup);
        setenv("ZDOTDIR", dir, 1);
    }
    int pid = forkpty(master,NULL,NULL,&size);
    if (!pid) {
        signal(SIGPIPE,SIG_DFL);
        execl(shell,shell,"-l",(char*)NULL);
        _exit(127);
    }
    return pid;
}
void resize_shell(int fd,int rows,int cols) {
    struct winsize size = {rows,cols,0,0};
    ioctl(fd,TIOCSWINSZ,&size);
}
