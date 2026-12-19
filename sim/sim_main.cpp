// Test bench of the Pocket simulator: makes the clocks, plays the part of the Pocket's firmware
// on the bridge (boot sequence, file loading, buttons, save read back) and writes what the core
// puts out: screenshots, sound, a log of the serial link.
//
// It runs a plan, a text file with one command per line (sim/run.py writes it from a scenario
// and the core's JSON files):
//
//   out <dir>                    where the output files go
//   gap <n>                      clk_74a cycles between two bridge accesses (default 150)
//   idle74 <n>                   while the bridge is idle, clk_74a runs n times slower (default 1)
//   adapter <0|1>                host command 00B1, 1 = "Play Cartridge"
//   table <index> <id> <size>    entry of the data slot table
//   load <id> <addr> <file>      host command 0082 and the file's bytes to <addr>
//   complete                     host command 008F
//   rtc <epoch seconds>          host command 0090
//   ready                        waits for the core's "Ready to Run" (0140)
//   write <addr> <data>          one bridge write (interact.json settings)
//   start                        host command 0011, Reset Exit
//   wait <frames>                lets the core run for so many Game Boy pictures (16.74 ms each)
//   keys <pad> <mask>            the buttons held on controller 1 or 2 (APF bit order)
//   shot <name>                  <name>.png (the Pocket's picture), <name>_gb1.png, <name>_gb2.png
//   stop                         host command 0010, Reset Enter
//   unload <id> <index> <addr> <file>   reads a save back as the Pocket does when the core exits
//   menu <0|1>                   host command 00B0
// Numbers may be decimal or 0x hex.

#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <ctime>
#include <fstream>
#include <sstream>
#include <string>
#include <vector>
#include <zlib.h>

#include "Vsim_top.h"
#include "verilated.h"

static Vsim_top *top;
static VerilatedContext *ctx;

// ---------------------------------------------------------------- output helpers

static void write_png(const std::string &path, const std::vector<uint8_t> &rgb, int w, int h) {
  if (w <= 0 || h <= 0) { fprintf(stderr, "no picture yet for %s\n", path.c_str()); return; }
  std::vector<uint8_t> raw;
  raw.reserve((size_t)(w * 3 + 1) * h);
  for (int y = 0; y < h; y++) {
    raw.push_back(0);
    raw.insert(raw.end(), rgb.begin() + (size_t)y * w * 3, rgb.begin() + (size_t)(y + 1) * w * 3);
  }
  uLongf zlen = compressBound(raw.size());
  std::vector<uint8_t> z(zlen);
  compress2(z.data(), &zlen, raw.data(), raw.size(), 9);
  FILE *f = fopen(path.c_str(), "wb");
  if (!f) { perror(path.c_str()); exit(1); }
  auto be32 = [](uint8_t *p, uint32_t v) { p[0] = v >> 24; p[1] = v >> 16; p[2] = v >> 8; p[3] = v; };
  auto chunk = [&](const char *type, const uint8_t *data, uint32_t len) {
    uint8_t b[4];
    be32(b, len); fwrite(b, 1, 4, f);
    uint32_t crc = crc32(0, (const Bytef *)type, 4);
    if (len) crc = crc32(crc, data, len);
    fwrite(type, 1, 4, f);
    if (len) fwrite(data, 1, len, f);
    be32(b, crc); fwrite(b, 1, 4, f);
  };
  fwrite("\x89PNG\r\n\x1a\n", 1, 8, f);
  uint8_t ihdr[13];
  be32(ihdr, w); be32(ihdr + 4, h);
  ihdr[8] = 8; ihdr[9] = 2; ihdr[10] = 0; ihdr[11] = 0; ihdr[12] = 0;
  chunk("IHDR", ihdr, 13);
  chunk("IDAT", z.data(), (uint32_t)zlen);
  chunk("IEND", nullptr, 0);
  fclose(f);
}

// ---------------------------------------------------------------- captures

// the picture on the Pocket's video pins
struct Video {
  std::vector<uint8_t> cur, last;
  int x = 0, y = 0, w = 0, last_w = 0, last_h = 0;
  bool de_prev = false;
  uint64_t frames = 0;
  void sample() {
    bool de = top->video_de, vs = top->video_vs;
    if (vs) {
      if (y > 0 && w > 0) {
        last.assign((size_t)w * y * 3, 0);
        for (int r = 0; r < y; r++)
          memcpy(&last[(size_t)r * w * 3], &cur[(size_t)r * 512 * 3], (size_t)w * 3);
        last_w = w; last_h = y;
      }
      x = y = w = 0;
      frames++;
    }
    if (de) {
      if (cur.empty()) cur.resize(512 * 512 * 3);
      if (x < 512 && y < 512) {
        uint32_t c = top->video_rgb;
        uint8_t *p = &cur[((size_t)y * 512 + x) * 3];
        p[0] = c >> 16; p[1] = c >> 8; p[2] = c;
      }
      x++;
    } else if (de_prev) {
      if (x > w) w = x;
      x = 0; y++;
    }
    de_prev = de;
  }
};

// the LCD stream of one Game Boy, before the core's video output (160 x 144, 15 bit colour)
struct Lcd {
  std::vector<uint16_t> cur = std::vector<uint16_t>(160 * 144, 0x7fff);
  std::vector<uint16_t> last = std::vector<uint16_t>(160 * 144, 0x7fff);
  int ptr = 0;
  bool off_prev = true, seen = false;
  uint64_t frames = 0;
  void sample(bool pix, uint16_t data, int mode, bool on) {
    bool off = !on || mode == 1;
    if (off != off_prev) {
      if (off && ptr > 0) { last = cur; seen = true; frames++; }
      ptr = 0;
    }
    off_prev = off;
    if (pix && !off && ptr < 160 * 144) cur[ptr++] = data;
  }
  void png(const std::string &path) {
    std::vector<uint8_t> rgb(160 * 144 * 3);
    for (int i = 0; i < 160 * 144; i++) {
      uint16_t c = last[i];
      int r = c & 31, g = (c >> 5) & 31, b = (c >> 10) & 31;
      rgb[i * 3] = (r << 3) | (r >> 2); rgb[i * 3 + 1] = (g << 3) | (g >> 2); rgb[i * 3 + 2] = (b << 3) | (b >> 2);
    }
    write_png(path, rgb, 160, 144);
  }
};

static Video video;
static Lcd lcd1, lcd2;
static std::string outdir = ".";
static FILE *linklog = nullptr, *wav = nullptr;
static uint32_t wav_samples = 0;
static double wav_acc = 0;
static bool ser1_prev = false, ser2_prev = false;
static uint64_t ser_count = 0;
extern uint64_t frame_no;

// ---------------------------------------------------------------- clocks

// One tick is half a period of clk_ram (67.10886 MHz): 7.45058 ns. clk_sys is a quarter and
// clk_vid a twentieth of the tick rate, as from the core's PLL. clk_74a (74.25 MHz) runs free.
static const double TICK_PS = 1e12 / (2 * 67108860.0);
static const double HALF_74A = 67108860.0 / 74250000.0;   // in ticks
static uint64_t tick = 0;
static double next_a = 0.37;
static uint64_t posedges_74a = 0;
static int a_div = 1, idle_div = 1;

static void on_sys_posedge() {   // signals as this clock edge sees them
  lcd1.sample(top->gb1_lcd_pix, top->gb1_lcd_data, top->gb1_lcd_mode, top->gb1_lcd_on);
  lcd2.sample(top->gb2_lcd_pix, top->gb2_lcd_data, top->gb2_lcd_mode, top->gb2_lcd_on);
  bool s1 = top->gb1_ser_irq, s2 = top->gb2_ser_irq;
  if ((s1 && !ser1_prev) || (s2 && !ser2_prev)) {
    ser_count++;
    if (linklog) {
      double ms = tick * TICK_PS / 1e9;
      if (s1 && !ser1_prev)
        fprintf(linklog, "%10.3f ms  frame %5llu  GB1 received %02X (%s)\n", ms,
                (unsigned long long)frame_no, top->gb1_ser_sb, top->gb1_ser_master ? "own clock" : "clock from GB2");
      if (s2 && !ser2_prev)
        fprintf(linklog, "%10.3f ms  frame %5llu  GB2 received %02X (%s)\n", ms,
                (unsigned long long)frame_no, top->gb2_ser_sb, top->gb2_ser_master ? "own clock" : "clock from GB1");
    }
  }
  ser1_prev = s1; ser2_prev = s2;
  if (wav) {
    wav_acc += 48000.0 / 33554430.0;
    if (wav_acc >= 1.0) {
      wav_acc -= 1.0;
      int16_t s[2] = {(int16_t)top->audio_l, (int16_t)top->audio_r};
      fwrite(s, 2, 2, wav);
      wav_samples++;
    }
  }
}

// advances to the next clock edge; returns true if it was a rising edge of clk_74a
static bool step() {
  if (next_a < (double)(tick + 1)) {
    ctx->time((uint64_t)(next_a * TICK_PS));
    top->clk_74a = !top->clk_74a;
    next_a += HALF_74A * a_div;
    top->eval();
    if (top->clk_74a) { posedges_74a++; return true; }
    return false;
  }
  tick++;
  ctx->time((uint64_t)(tick * TICK_PS));
  if ((tick & 3) == 0) on_sys_posedge();
  if (tick % 20 == 0) video.sample();
  top->clk_ram = !(tick & 1);
  if ((tick & 1) == 0) top->clk_sys = !((tick >> 1) & 1);
  if (tick % 10 == 0) top->clk_vid = !((tick / 10) & 1);
  top->eval();
  return false;
}

static void cycles74(int n) {
  while (n > 0) if (step()) n--;
}

// ---------------------------------------------------------------- the Pocket's side of the bridge

static int bridge_gap = 150;

static void bridge_write(uint32_t addr, uint32_t data) {
  top->bridge_addr = addr;
  top->bridge_wr_data = data;
  top->bridge_wr = 1;
  cycles74(1);
  top->bridge_wr = 0;
  cycles74(bridge_gap - 1);
}

static uint32_t bridge_read(uint32_t addr) {
  top->bridge_addr = addr;
  top->bridge_rd = 1;
  cycles74(1);
  top->bridge_rd = 0;
  cycles74(bridge_gap - 1);
  return top->bridge_rd_data;
}

static void serve_target();

static uint32_t host_cmd(uint16_t cmd, uint32_t p0 = 0, uint32_t p1 = 0, uint32_t p2 = 0) {
  bridge_write(0xF8000020, p0);
  bridge_write(0xF8000024, p1);
  bridge_write(0xF8000028, p2);
  bridge_write(0xF8000000, 0x434D0000u | cmd);
  for (int i = 0; i < 100000; i++) {
    uint32_t st = bridge_read(0xF8000000);
    if ((st >> 16) == 0x4F4B) return st & 0xffff;
  }
  fprintf(stderr, "host command %04X: no answer from the core\n", cmd);
  exit(2);
}

static bool ready_seen = false;

// target commands: what the core asks the Pocket to do
static void serve_target_cmd(uint32_t t);
static void serve_target() {
  int div = a_div;
  a_div = 1;
  uint32_t t = bridge_read(0xF8001000);
  if ((t >> 16) == 0x636D) serve_target_cmd(t);
  a_div = div;
}

static void serve_target_cmd(uint32_t t) {
  uint16_t cmd = t & 0xffff;
  if (cmd == 0x0140) {
    ready_seen = true;
    bridge_write(0xF8001000, 0x6F6B0000);
    return;
  }
  uint32_t p0 = bridge_read(0xF8001020), p1 = bridge_read(0xF8001024);
  uint32_t p2 = bridge_read(0xF8001028), p3 = bridge_read(0xF800102C);
  bridge_write(0xF8001000, 0x62750000u | cmd);
  if (cmd == 0x0184) {          // data slot write: the core hands over <length> bytes
    char name[64];
    snprintf(name, sizeof name, "/slot_%u_write.bin", p0 & 0xffff);
    FILE *f = fopen((outdir + name).c_str(), "wb");
    for (uint32_t a = 0; a < p3; a += 4) {
      uint32_t d = bridge_read(p2 + a);
      uint8_t b[4] = {(uint8_t)(d >> 24), (uint8_t)(d >> 16), (uint8_t)(d >> 8), (uint8_t)d};
      if (f) fwrite(b, 1, (p3 - a) < 4 ? (p3 - a) : 4, f);
    }
    if (f) fclose(f);
    printf("target command 0184: slot %u, %u bytes from %08X\n", p0 & 0xffff, p3, p2);
  } else if (cmd == 0x0192) {   // open file: name and size in a struct at p1
    std::string fn;
    for (uint32_t a = 0; a < 256; a += 4) {
      uint32_t d = bridge_read(p1 + a);
      for (int k = 3; k >= 0; k--) { char c = (d >> (k * 8)) & 0xff; if (!c) { a = 256; break; } fn += c; }
    }
    printf("target command 0192: slot %u opens \"%s\"\n", p0 & 0xffff, fn.c_str());
  } else {
    printf("target command %04X (parameters %08X %08X %08X %08X): answered ok, nothing done\n", cmd, p0, p1, p2, p3);
  }
  bridge_write(0xF8001000, 0x6F6B0000u | cmd);
}

// One "frame" of a plan is the time a Game Boy needs for a picture: 70224 dots at 4.194304 MHz,
// 16.74 ms. The core's video output is no clock for this: it pauses while a game has the LCD
// switched off.
static const uint64_t FRAME_TICKS = 70224ull * 8 * 4;
uint64_t frame_no = 0;

static void wait_frames(uint64_t n) {
  a_div = idle_div;
  for (uint64_t i = 0; i < n; i++) {
    uint64_t end = tick + FRAME_TICKS;
    while (tick < end) step();
    frame_no++;
    serve_target();   // the Pocket looks for requests of the core now and then
    a_div = idle_div;
  }
  a_div = 1;
}

// ---------------------------------------------------------------- plan

static uint32_t num(const std::string &s) { return (uint32_t)strtoul(s.c_str(), nullptr, 0); }

static void wav_header(FILE *f, uint32_t samples) {
  uint32_t bytes = samples * 4, v;
  uint16_t h;
  fseek(f, 0, SEEK_SET);
  fwrite("RIFF", 1, 4, f); v = 36 + bytes; fwrite(&v, 4, 1, f);
  fwrite("WAVEfmt ", 1, 8, f); v = 16; fwrite(&v, 4, 1, f);
  h = 1; fwrite(&h, 2, 1, f); h = 2; fwrite(&h, 2, 1, f);
  v = 48000; fwrite(&v, 4, 1, f); v = 48000 * 4; fwrite(&v, 4, 1, f);
  h = 4; fwrite(&h, 2, 1, f); h = 16; fwrite(&h, 2, 1, f);
  fwrite("data", 1, 4, f); fwrite(&bytes, 4, 1, f);
}

int main(int argc, char **argv) {
  ctx = new VerilatedContext;
  ctx->commandArgs(argc, argv);
  top = new Vsim_top{ctx};
  const char *plan_path = nullptr;
  for (int i = 1; i < argc; i++) if (argv[i][0] != '+') plan_path = argv[i];
  if (!plan_path) { fprintf(stderr, "usage: Vsim_top <plan> [+mifdir=<dir>]\n"); return 1; }
  std::ifstream plan(plan_path);
  if (!plan) { perror(plan_path); return 1; }

  top->clk_74a = 0; top->clk_ram = 1; top->clk_sys = 1; top->clk_vid = 1;
  top->eval();

  time_t wall0 = time(nullptr);
  uint64_t run_tick0 = 0;
  time_t run_wall0 = 0;
  bool started = false;

  // "Pocket waits 100 ms" is shortened: the core has nothing to do but lock its PLL
  cycles74(2000);
  for (int i = 0;; i++) {
    uint32_t st = host_cmd(0x0000);
    if (st != 1) break;
    if (i > 1000) { fprintf(stderr, "core stays in the booting state\n"); return 2; }
  }

  std::string line;
  int lineno = 0;
  while (std::getline(plan, line)) {
    lineno++;
    std::istringstream is(line);
    std::vector<std::string> a;
    std::string w;
    while (is >> w) a.push_back(w);
    if (a.empty() || a[0][0] == '#') continue;
    const std::string &c = a[0];
    auto need = [&](size_t n) {
      if (a.size() != n + 1) { fprintf(stderr, "plan line %d: %s takes %zu arguments\n", lineno, c.c_str(), n); exit(1); }
    };
    if (c == "out") {
      need(1); outdir = a[1];
      linklog = fopen((outdir + "/link.log").c_str(), "w");
      wav = fopen((outdir + "/sound.wav").c_str(), "wb");
      if (wav) wav_header(wav, 0);
    } else if (c == "gap") { need(1); bridge_gap = num(a[1]);
    } else if (c == "idle74") { need(1); idle_div = num(a[1]) ? num(a[1]) : 1;
    } else if (c == "adapter") { need(1); host_cmd(0x00B1, num(a[1]) ? 0x01000000 : 0);
    } else if (c == "menu") { need(1); host_cmd(0x00B0, num(a[1]));
    } else if (c == "table") {
      need(3);
      bridge_write(0xF8002000 + num(a[1]) * 8, num(a[2]));
      bridge_write(0xF8002004 + num(a[1]) * 8, num(a[3]));
    } else if (c == "load") {
      need(3);
      FILE *f = fopen(a[3].c_str(), "rb");
      if (!f) { perror(a[3].c_str()); return 1; }
      std::vector<uint8_t> d;
      uint8_t buf[65536]; size_t n;
      while ((n = fread(buf, 1, sizeof buf, f)) > 0) d.insert(d.end(), buf, buf + n);
      fclose(f);
      uint32_t size = d.size();
      while (d.size() & 3) d.push_back(0);
      uint32_t r = host_cmd(0x0082, num(a[1]), size);
      if (r) { fprintf(stderr, "slot %s: the core answered %u to the write request\n", a[1].c_str(), r); return 2; }
      uint32_t addr = num(a[2]);
      for (size_t i = 0; i < d.size(); i += 4)
        bridge_write(addr + i, (d[i] << 24) | (d[i + 1] << 16) | (d[i + 2] << 8) | d[i + 3]);
      cycles74(2000);
      printf("loaded slot %s: %u bytes (%s)\n", a[1].c_str(), size, a[3].c_str());
      fflush(stdout);
    } else if (c == "complete") { host_cmd(0x008F);
    } else if (c == "rtc") {
      need(1);
      time_t t = num(a[1]);
      struct tm g; gmtime_r(&t, &g);
      auto bcd = [](int v) { return (uint32_t)(((v / 10) << 4) | (v % 10)); };
      uint32_t date = (bcd((g.tm_year + 1900) / 100) << 24) | (bcd(g.tm_year % 100) << 16) | (bcd(g.tm_mon + 1) << 8) | bcd(g.tm_mday);
      uint32_t tod = (bcd(g.tm_hour) << 24) | (bcd(g.tm_min) << 16) | (bcd(g.tm_sec) << 8) | g.tm_wday;
      host_cmd(0x0090, (uint32_t)t, date, tod);
    } else if (c == "ready") {
      for (int i = 0; i < 20000 && !ready_seen; i++) serve_target();
      if (!ready_seen) { fprintf(stderr, "the core never sent Ready to Run\n"); return 2; }
    } else if (c == "write") { need(2); bridge_write(num(a[1]), num(a[2]));
    } else if (c == "start") {
      host_cmd(0x0011);
      started = true; run_tick0 = tick; run_wall0 = time(nullptr);
      printf("boot sequence done after %.1f ms of simulated time (%ld s)\n", tick * TICK_PS / 1e9, (long)(run_wall0 - wall0));
      fflush(stdout);
    } else if (c == "wait") { need(1); wait_frames(num(a[1]));
    } else if (c == "keys") {
      need(2);
      if (num(a[1]) == 2) top->cont2_key = num(a[2]); else top->cont1_key = num(a[2]);
    } else if (c == "shot") {
      need(1);
      write_png(outdir + "/" + a[1] + ".png", video.last, video.last_w, video.last_h);
      lcd1.png(outdir + "/" + a[1] + "_gb1.png");
      if (lcd2.seen) lcd2.png(outdir + "/" + a[1] + "_gb2.png");
      printf("frame %llu: shot %s (%dx%d, on screen: GB%d, PC %04X / %04X, %llu serial transfers so far)\n",
             (unsigned long long)frame_no, a[1].c_str(), video.last_w, video.last_h, top->view2 ? 2 : 1,
             top->gb1_pc, top->gb2_pc, (unsigned long long)ser_count);
      fflush(stdout);
      if (linklog) fflush(linklog);
    } else if (c == "stop") { host_cmd(0x0010);
    } else if (c == "unload") {
      need(4);
      // the size the core wrote to the data slot table (its read port answers one access late)
      bridge_read(0xF8002004 + num(a[2]) * 8);
      uint32_t size = bridge_read(0xF8002004 + num(a[2]) * 8);
      uint32_t r = host_cmd(0x0080, num(a[1]));
      uint32_t addr = num(a[3]);
      FILE *f = fopen(a[4].c_str(), "wb");
      if (!f) { perror(a[4].c_str()); return 1; }
      // (on the Pocket a read returns the word of the access before; here bridge_read waits
      // for the gap and then takes the word, which is the same thing)
      for (uint32_t i = 0; i < size; i += 4) {
        uint32_t d = bridge_read(addr + i);
        uint8_t b[4] = {(uint8_t)(d >> 24), (uint8_t)(d >> 16), (uint8_t)(d >> 8), (uint8_t)d};
        fwrite(b, 1, (size - i) < 4 ? (size - i) : 4, f);
      }
      fclose(f);
      printf("unloaded slot %s: %u bytes (answer %u) to %s\n", a[1].c_str(), size, r, a[4].c_str());
    } else {
      fprintf(stderr, "plan line %d: unknown command %s\n", lineno, c.c_str());
      return 1;
    }
  }

  if (wav) { wav_header(wav, wav_samples); fclose(wav); }
  if (linklog) fclose(linklog);
  top->final();
  time_t wall1 = time(nullptr);
  if (started) {
    double sim_s = (tick - run_tick0) * TICK_PS / 1e12;
    double wall_s = (double)(wall1 - run_wall0);
    printf("ran %.2f s of Game Boy time in %.0f s: %.1f %% of real speed, %.0f s per second\n",
           sim_s, wall_s, wall_s > 0 ? 100.0 * sim_s / wall_s : 0.0, sim_s > 0 ? wall_s / sim_s : 0.0);
  }
  printf("total %ld s, %llu pictures, %llu serial transfers\n", (long)(wall1 - wall0),
         (unsigned long long)video.frames, (unsigned long long)ser_count);
  return 0;
}
