#include <verilated.h>
#include <verilated_vcd_c.h>
#include "Vtestbench_top.h"

int main(int argc, char** argv) {
  VerilatedContext* contextp = new VerilatedContext;
  contextp->commandArgs(argc, argv);
  contextp->traceEverOn(true);

  Vtestbench_top* dut = new Vtestbench_top{contextp};
  VerilatedVcdC* tracep = new VerilatedVcdC;

  dut->trace(tracep, 3);
  tracep->open("wave.vcd");

  while (!contextp->gotFinish()) {
    dut->eval();
    tracep->dump(contextp->time());
    contextp->timeInc(1);
  }

  tracep->close();
  delete tracep;
  delete dut;
  delete contextp;
  return 0;
}
