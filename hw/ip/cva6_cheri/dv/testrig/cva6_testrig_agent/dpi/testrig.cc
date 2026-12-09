// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

#include "testrig.hh"

#include <arpa/inet.h>
#include <netinet/in.h>
#include <poll.h>
#include <sys/socket.h>
#include <unistd.h>

#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <string>

namespace TestRIG {

// Returns false if the peer closed the connection or an error occurred.
static bool recv_all(int fd, void* buf, std::size_t len) {
  char* p = static_cast<char*>(buf);
  while (len > 0) {
    ssize_t n = recv(fd, p, len, 0);
    if (n <= 0) return false;
    p += n;
    len -= n;
  }
  return true;
}

static bool send_all(int fd, const void* buf, std::size_t len) {
  const char* p = static_cast<const char*>(buf);
  while (len > 0) {
    ssize_t n = send(fd, p, len, MSG_NOSIGNAL);
    if (n <= 0) return false;
    p += n;
    len -= n;
  }
  return true;
}

// Returns true if fd becomes readable within timeout_ms.
static bool wait_readable(int fd, std::uint32_t timeout_ms) {
  pollfd pfd = {fd, POLLIN, 0};
  return poll(&pfd, 1, timeout_ms) > 0;
}

[[noreturn]] static void fail(const char* what) {
  std::perror(what);
  std::exit(EXIT_FAILURE);
}

// TestRIG connects once and closes the connection when it has run all of its tests.
bool Connection::get_next_instruction(
    RVFI_DII_Instruction_Packet& instruction_pkt, std::uint32_t timeout_ms) {
  if (closed) return false;

  if (conn_fd == -1) {
    if (!wait_readable(listen_fd, timeout_ms)) return false;
    conn_fd = accept(listen_fd, nullptr, nullptr);
    if (conn_fd == -1) fail("accept");
  }

  if (!wait_readable(conn_fd, timeout_ms)) return false;
  if (!recv_all(conn_fd, &instruction_pkt, sizeof(instruction_pkt))) {
    closed = true;
    return false;
  }
  return true;
}

void Connection::put_execution(RVFI_DII_Execution_Packet& execution_pkt) {
  if (conn_fd == -1 || closed) return;
  send_all(conn_fd, &execution_pkt, sizeof(execution_pkt));
}

// Listens on a port the OS picks, and writes it to PORT_FILE once listening, for testrig_run.py.
Connection::Connection() {
  listen_fd = socket(AF_INET, SOCK_STREAM, 0);
  if (listen_fd == -1) fail("socket");

  sockaddr_in addr;
  std::memset(&addr, 0, sizeof(addr));
  addr.sin_family = AF_INET;
  addr.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
  addr.sin_port = 0;
  if (bind(listen_fd, reinterpret_cast<sockaddr*>(&addr), sizeof(addr)) == -1) fail("bind");
  if (listen(listen_fd, 1) == -1) fail("listen");

  socklen_t len = sizeof(addr);
  if (getsockname(listen_fd, reinterpret_cast<sockaddr*>(&addr), &len) == -1) fail("getsockname");
  unsigned port = ntohs(addr.sin_port);
  std::printf("---- RVFI_DII socket listening on port %u\n", port);

  // Written under a temporary name and renamed, so the file is never seen half written.
  std::string tmp = std::string(PORT_FILE) + ".tmp";
  std::FILE* f = std::fopen(tmp.c_str(), "w");
  if (f == nullptr) fail("fopen");
  std::fprintf(f, "%u\n", port);
  std::fclose(f);
  if (std::rename(tmp.c_str(), PORT_FILE) == -1) fail("rename");
}

}; // namespace TestRIG
