/* gps-relay: between gpsd (port 2947) and Lomiri's location service, which connects here (port 2948)
 *
 * The location service connects to gpsd once, when it starts, and never again. gpsd closes a connection that has asked for
 * nothing for 15 minutes: from then on no app got a position. It also takes one report in about 1.2 seconds, while gpsd sends
 * several a second, so what it told the apps grew older and older. And it wants a height, which a position from three
 * satellites does not have.
 * Here its connection stays open for good. gpsd is connected only while positions are wanted (so the receiver is off
 * otherwise), and of its reports only the newest position is passed on, at the speed they are taken. */
#include <arpa/inet.h>
#include <errno.h>
#include <poll.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>

#define EVERY 1500 /* ms between two reports */
static const char WATCH[] = "?WATCH={\"enable\":true,\"json\":true}\n";

static long now(void) {
    struct timespec t;
    clock_gettime(CLOCK_MONOTONIC, &t);
    return t.tv_sec * 1000L + t.tv_nsec / 1000000;
}

static struct sockaddr_in local(int port) {
    struct sockaddr_in a = {.sin_family = AF_INET, .sin_port = htons(port)};
    a.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
    return a;
}

static int gpsd(void) {
    struct sockaddr_in a = local(2947);
    int s = socket(AF_INET, SOCK_STREAM | SOCK_CLOEXEC, 0);
    if (s < 0) return -1;
    if (connect(s, (struct sockaddr *)&a, sizeof a) || write(s, WATCH, sizeof WATCH - 1) != sizeof WATCH - 1) {
        close(s);
        return -1;
    }
    return s;
}

/* a report from gpsd: kept when it is a position (mode 2 or 3); without a height it gets one, 0 */
static void take(const char *l, char *best, size_t size) {
    if (!strstr(l, "\"class\":\"TPV\"") || !strstr(l, "\"lat\":") || !strstr(l, "\"lon\":")) return;
    const char *lat = strstr(l, "\"lat\":");
    if (strstr(l, "\"alt")) snprintf(best, size, "%s\n", l);
    else snprintf(best, size, "%.*s\"alt\":0.0,%s\n", (int)(lat - l), l, lat);
}

static void serve(int c) {
    static char in[16384], best[4096];
    size_t n = 0;
    int up = -1, wanted = 0;
    long sent = 0, tried = -5000;
    for (;;) {
        long t = now();
        if (wanted && up < 0 && t - tried > 2000) {
            tried = t;
            up = gpsd();
            n = 0;
        }
        if (best[0] && t - sent >= EVERY) {
            if (write(c, best, strlen(best)) < 0) return;
            best[0] = 0;
            sent = t;
        }
        struct pollfd p[2] = {{.fd = c, .events = POLLIN}, {.fd = up, .events = POLLIN}};
        poll(p, 2, wanted ? 300 : -1);
        if (p[0].revents) {
            char q[512];
            ssize_t r = read(c, q, sizeof q - 1);
            if (r <= 0) return;
            q[r] = 0;
            if (strstr(q, "\"enable\":true")) wanted = 1;
            if (strstr(q, "\"enable\":false")) {
                wanted = 0;
                best[0] = 0;
                if (up >= 0) close(up);
                up = -1;
                continue;
            }
        }
        if (up >= 0 && p[1].revents) {
            if (n >= sizeof in - 1) n = 0;
            ssize_t r = read(up, in + n, sizeof in - 1 - n);
            if (r <= 0) {
                close(up);
                up = -1;
                continue;
            }
            n += r;
            in[n] = 0;
            char *s = in, *e;
            while ((e = strchr(s, '\n'))) {
                *e = 0;
                if (e > s && e[-1] == '\r') e[-1] = 0;
                take(s, best, sizeof best);
                s = e + 1;
            }
            n = strlen(s);
            memmove(in, s, n);
        }
    }
}

int main(void) {
    struct sockaddr_in a = local(2948);
    int one = 1, l = socket(AF_INET, SOCK_STREAM | SOCK_CLOEXEC, 0);
    signal(SIGCHLD, SIG_IGN);
    signal(SIGPIPE, SIG_IGN);
    setsockopt(l, SOL_SOCKET, SO_REUSEADDR, &one, sizeof one);
    if (l < 0 || bind(l, (struct sockaddr *)&a, sizeof a) || listen(l, 4)) {
        perror("gps-relay");
        return 1;
    }
    for (;;) {
        int c = accept(l, NULL, NULL);
        if (c < 0) continue;
        if (!fork()) {
            close(l);
            serve(c);
            _exit(0);
        }
        close(c);
    }
}
