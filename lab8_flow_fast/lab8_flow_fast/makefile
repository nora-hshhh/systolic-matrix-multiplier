PYTHON ?= python3
CXX ?= g++
LINK ?= $(CXX)
SIZE ?= 512

.PHONY: default generate_input verilator verilator-build verilator-run verilator-all check_result clean

default:
	iverilog -o wave testbench_top.v
	vvp -n wave

generate_input:
	MATRIX_SIZE=$(SIZE) $(PYTHON) InputGen.py

verilator:
	verilator -cc -trace -GMATRIX_SIZE=$(SIZE) testbench_top.v -exe sim_main.cpp

verilator-build: verilator
	$(PYTHON) -c "import pathlib, shutil; pathlib.Path('obj_dir').mkdir(exist_ok=True); shutil.copyfile('input_mem.csv', 'obj_dir/input_mem.csv')"
	$(MAKE) -C obj_dir -f Vtestbench_top.mk CXX="$(CXX)" LINK="$(LINK)"

verilator-run:
	cd obj_dir && ./Vtestbench_top

verilator-all: generate_input verilator-build verilator-run

check_result:
	MATRIX_SIZE=$(SIZE) $(PYTHON) CheckResult.py

clean:
	$(PYTHON) -c "import pathlib; [p.unlink() for p in map(pathlib.Path, ['wave', 'wave.vcd', 'result_mem.csv', 'input_mem.csv', 'in.npy']) if p.exists()]"
