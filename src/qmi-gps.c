// qmi-gps: the position from a Qualcomm modem, for gpsd.
// The GPS receiver is part of the modem and answers over QRTR, in QMI messages (service 16, "location"). This program offers
// /run/gps, a terminal like that of any GPS mouse, and writes the receiver's NMEA lines to it. The receiver runs only while
// somebody has /run/gps open; gpsd opens it when an app asks for the position. Nothing is stored or logged but states.
#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <grp.h>
#include <linux/qrtr.h>
#include <poll.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/stat.h>
#include <sys/timex.h>
#include <termios.h>
#include <time.h>
#include <unistd.h>

#define LINK "/run/gps"
enum { DMS = 2, LOC = 16 };                 // QMI services
enum { EVENTS = 0x21, START = 0x22, STOP = 0x23, NMEA = 0x26, TIME = 0x38, UNLOCK = 0x3a, SET_MODE = 0x2e };

struct service { int id, sock; struct sockaddr_qrtr at; int here; };
static struct service dms = { .id = DMS }, loc = { .id = LOC };
static uint16_t txn;

static uint8_t *tlv(uint8_t *p, uint8_t type, const void *v, uint16_t len)
{
	*p++ = type; memcpy(p, &len, 2); memcpy(p + 2, v, len); return p + 2 + len;
}
#define TLV(p, type, T, v) tlv(p, type, &(T){ v }, sizeof(T))

static void send_msg(struct service *s, uint16_t msg, const uint8_t *body, const uint8_t *end)
{
	uint8_t b[256] = { 0 }; uint16_t len = end - body;

	if (!s->here) return;
	txn++; memcpy(b + 1, &txn, 2); memcpy(b + 3, &msg, 2); memcpy(b + 5, &len, 2); memcpy(b + 7, body, len);
	if (sendto(s->sock, b, 7 + len, 0, (void *)&s->at, sizeof s->at) < 0) fprintf(stderr, "message %#x: %s\n", msg, strerror(errno));
}

static int clock_is_right(void) { struct timex t = { 0 }; return adjtimex(&t) != TIME_ERROR; }

static void receiver(int on)
{
	uint8_t b[128], *p;

	printf("receiver %s\n", on ? "on" : "off"); fflush(stdout);
	if (!on) { p = TLV(b, 1, uint8_t, 1); send_msg(&loc, STOP, b, p); return; }
	p = TLV(b, 1, uint8_t, 0); send_msg(&dms, SET_MODE, b, p);	// online: in low power mode the receiver stays off
	p = TLV(b, 1, uint64_t, 1 | 4); send_msg(&loc, EVENTS, b, p);	// position reports, NMEA
	p = TLV(b, 1, uint32_t, 1); send_msg(&loc, UNLOCK, b, p);	// 1: no lock
	if (clock_is_right()) {						// the time shortens the first search
		struct timespec t; clock_gettime(CLOCK_REALTIME, &t);
		p = TLV(b, 1, uint64_t, t.tv_sec * 1000ull + t.tv_nsec / 1000000);
		p = TLV(p, 2, uint32_t, 2000); send_msg(&loc, TIME, b, p);
	}
	p = TLV(b, 1, uint8_t, 1);		// session 1
	p = TLV(p, 0x10, uint32_t, 1);		// again and again
	p = TLV(p, 0x11, uint32_t, 3);		// high accuracy
	p = TLV(p, 0x12, uint32_t, 1);		// positions on the way to it, too
	p = TLV(p, 0x13, uint32_t, 1000);	// ms between two
	send_msg(&loc, START, b, p);
}

static void look_up(struct service *s)
{
	struct qrtr_ctrl_pkt c = { .cmd = QRTR_TYPE_NEW_LOOKUP, .server.service = s->id };
	struct sockaddr_qrtr a; socklen_t n = sizeof a;

	s->sock = socket(AF_QIPCRTR, SOCK_DGRAM | SOCK_CLOEXEC | SOCK_NONBLOCK, 0);
	if (s->sock < 0 || getsockname(s->sock, (void *)&a, &n)) { perror("qrtr"); exit(1); }
	a.sq_port = QRTR_PORT_CTRL;
	if (sendto(s->sock, &c, sizeof c, 0, (void *)&a, sizeof a) < 0) { perror("lookup"); exit(1); }
}

// reads one message; 1 when the service has just come
static int receive(struct service *s, int tty)
{
	uint8_t b[8192]; struct sockaddr_qrtr from; socklen_t fl = sizeof from;
	ssize_t n = recvfrom(s->sock, b, sizeof b, 0, (void *)&from, &fl);

	if (n < 0) return 0;
	if (from.sq_port == QRTR_PORT_CTRL) {
		struct qrtr_ctrl_pkt c; if (n < (ssize_t)sizeof c) return 0;
		memcpy(&c, b, sizeof c);
		if (c.cmd == QRTR_TYPE_DEL_SERVER && c.server.node == s->at.sq_node && c.server.port == s->at.sq_port) s->here = 0;
		if (c.cmd != QRTR_TYPE_NEW_SERVER || c.server.service != (unsigned)s->id) return 0;
		s->at = (struct sockaddr_qrtr){ AF_QIPCRTR, c.server.node, c.server.port }; s->here = 1; return 1;
	}
	uint16_t msg; if (n < 7) return 0;
	memcpy(&msg, b + 3, 2);
	for (ssize_t i = 7; i + 3 <= n; ) {
		uint16_t len; memcpy(&len, b + i + 1, 2); uint8_t type = b[i], *v = b + i + 3;
		if (i + 3 + len > n) break;
		if (b[0] == 2 && type == 2 && len >= 4 && (v[0] | v[1])) fprintf(stderr, "message %#x: error %d\n", msg, v[2] | v[3] << 8);
		if (b[0] == 4 && s->id == LOC && msg == NMEA && type == 1) {
			while (len && (!v[len - 1] || v[len - 1] == '\n' || v[len - 1] == '\r')) len--;
			char line[256]; int k = snprintf(line, sizeof line, "%.*s\r\n", (int)len, v);
			if (k > 2 && k < (int)sizeof line && write(tty, line, k) < 0 && errno != EAGAIN) perror("write");
		}
		i += 3 + len;
	}
	return 0;
}

int main(void)
{
	int tty = posix_openpt(O_RDWR | O_NOCTTY | O_NONBLOCK | O_CLOEXEC); struct termios t; struct group *g = getgrnam("dialout");
	const char *name;

	if (tty < 0 || grantpt(tty) || unlockpt(tty) || !(name = ptsname(tty))) { perror("pty"); return 1; }
	int s = open(name, O_RDWR | O_NOCTTY); tcgetattr(s, &t); cfmakeraw(&t); tcsetattr(s, TCSANOW, &t);
	if (chown(name, 0, g ? g->gr_gid : 0) || chmod(name, 0660)) perror(name);
	unlink(LINK); if (symlink(name, LINK)) { perror(LINK); return 1; }
	close(s);	// from here on the terminal says "hung up" until somebody opens it
	look_up(&dms); look_up(&loc);
	for (int open_ = 0;;) {
		struct pollfd f[3] = { { .fd = dms.sock, .events = POLLIN }, { .fd = loc.sock, .events = POLLIN }, { .fd = tty } }; char junk[512];
		poll(f, 2, 1000); poll(f + 2, 1, 0);
		int now = !(f[2].revents & POLLHUP);
		if (now) while (read(tty, junk, sizeof junk) > 0) ;	// what gpsd says to a GPS mouse
		if (f[0].revents) receive(&dms, tty);
		int came = f[1].revents ? receive(&loc, tty) : 0;
		if (now != open_ || (came && now)) receiver(now);
		open_ = now;
	}
}
