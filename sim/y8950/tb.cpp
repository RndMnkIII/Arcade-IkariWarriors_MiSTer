// Comparacion RTL (y8950.sv) contra ymfm: mismas escrituras, misma ROM.
#include "Vy8950.h"
#include "verilated.h"
#include "ymfm_opl.h"
#include <cstdio>
#include <cstdlib>
#include <vector>

static std::vector<uint8_t> rom(0x20000);
struct Intf : ymfm::ymfm_interface {
    uint8_t ymfm_external_read(ymfm::access_class t, uint32_t a) override {
        return t == ymfm::ACCESS_ADPCM_B ? rom[a & 0x1ffff] : 0xff;
    }
};

static Vy8950 *top;
static int lat = 0, div4 = 0, ticks_cen = 0;
static void cycle(bool cen) {
    top->cen = cen;
    if (top->rom_req != top->rom_ack) {          // latencia de memoria variable
        if (lat == 0) lat = 1 + rand() % 12;
        else if (--lat == 0) { top->rom_data = rom[top->rom_addr & 0x1ffff]; top->rom_ack = top->rom_req; }
    }
    top->clk = 0; top->eval(); top->clk = 1; top->eval();
}
static void bus(int a0, uint8_t d) {
    top->addr = a0; top->din = d; top->cs_n = 0; top->wr_n = 0;
    for (int i = 0; i < 4; i++) cycle(false);
    top->cs_n = 1; top->wr_n = 1;
    for (int i = 0; i < 20; i++) cycle(false);
}

int main() {
    long total = 0, nonzero = 0, eos_seen = 0;
    for (int seed = 1; seed <= 400; seed++) {
        srand(seed);
        for (auto &b : rom) b = rand();
        Intf intf; ymfm::y8950 ref(intf); ref.reset();
        top = new Vy8950; top->adpcm_en = 1; top->cs_n = 1; top->wr_n = 1; top->rom_ack = 0; lat = 0;
        top->rst = 1; for (int i = 0; i < 2000; i++) cycle((i & 7) == 0);
        top->rst = 0; for (int i = 0; i < 4; i++) cycle(false);
        auto wr = [&](uint8_t r, uint8_t d) {
            ref.write_address(r); ref.write_data(d); bus(0, r); bus(1, d);
        };
        uint16_t start = rand() % 0x400, stop = start + rand() % 4;
        wr(0x08, (rand() % 8) ? 0x01 : 0x00);
        wr(0x09, start); wr(0x0a, start >> 8); wr(0x0b, stop); wr(0x0c, stop >> 8);
        uint16_t dn = (rand() % 3) ? 0x4000 + rand() % 0xC000 : rand() % 0x10000;
        wr(0x10, dn); wr(0x11, dn >> 8); wr(0x12, rand());
        wr(0x07, (rand() % 3) ? 0xa0 : 0xb0);
        for (int n = 0; n < 3000; n++) {
            if (rand() % 200 == 0) {
                static const uint8_t c7[] = {0xa0, 0xb0, 0x01, 0x00, 0x21, 0xa1, 0x20};
                switch (rand() % 8) {
                    case 0: case 1: wr(0x07, c7[rand() % 7]); break;
                    case 2: wr(0x04, (rand() & 1) ? 0x80 : (rand() & 0x18)); break;
                    case 3: wr(0x12, rand()); break;
                    case 4: wr(0x11, rand()); break;
                    case 5: wr(0x0b, stop + rand() % 3); break;
                    case 6: wr(0x09, rand()); break;
                    case 7: wr(0x07, 0xa0); break;
                }
            }
            ymfm::y8950::output_data o; ref.generate(&o, 1);
            for (int i = 0; i < 72; i++) { cycle(true); for (int k = 0; k < 3; k++) cycle(false); }
            int got = ymfm::roundtrip_fp((int16_t)top->snd);
            uint8_t st = top->dout, rs = ref.read_status();
            total++; nonzero += o.data[0] != 0; eos_seen += (rs & 0x10) != 0;
            if (got != o.data[0] || (st & 0x99) != (rs & 0x99)) {
                printf("FALLO seed=%d n=%d snd %d/%d estado %02x/%02x\n", seed, n, got, o.data[0], st, rs);
                return 1;
            }
        }
        delete top;
    }
    printf("OK: %ld muestras identicas (%ld con audio, %ld con EOS)\n", total, nonzero, eos_seen);
}
