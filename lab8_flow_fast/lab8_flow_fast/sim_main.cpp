#include <verilated.h>
#include <verilated_vcd_c.h>
#include <string>
#include "Vtestbench_top.h"

static vluint64_t main_time = 0;

double sc_time_stamp() {
  return static_cast<double>(main_time);
}

int main(int argc, char** argv) {
  Verilated::commandArgs(argc, argv);

  bool enable_trace = false;
  for (int i = 1; i < argc; ++i) {
    if (std::string(argv[i]) == "+trace") {
      enable_trace = true;
    }
  }
  Verilated::traceEverOn(enable_trace);

  Vtestbench_top* dut = new Vtestbench_top;
  VerilatedVcdC* tracep = nullptr;

  if (enable_trace) {
    tracep = new VerilatedVcdC;
    dut->trace(tracep, 3);
    tracep->open("wave.vcd");
  }

  dut->clk = 0;
  dut->comp_enb = 1;

  while (!Verilated::gotFinish()) {
    if (main_time >= 4) {
      dut->comp_enb = 0;
    }

    dut->clk = !dut->clk;
    dut->eval();
    if (tracep) {
      tracep->dump(main_time);
    }
    ++main_time;
  }

  if (tracep) {
    tracep->close();
  }
  delete tracep;
  delete dut;
  return 0;
}
