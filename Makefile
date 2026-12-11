# ==========================================
# Diretórios
# ==========================================
RTL_DIR = rtl
TB_DIR  = sim
SCRIPTS_DIR = synth
REPORTS_DIR = $(SCRIPTS_DIR)/reports
NETLIST_DIR = $(SCRIPTS_DIR)/netlist
# ==========================================
# Arquivos
# ==========================================
RTL_FILES = $(RTL_DIR)/*.sv $(RTL_DIR)/*/*.sv
TB_FILES  = $(TB_DIR)/*.sv

# Top do testbench
TOP = minisoc_top_tb
NETLIST_FILE = $(NETLIST_DIR)/minisoc_top_mapeada.v
SIMV_POST_SYNTH = simv_post_synth
LIBRARY_FILE = libs/saed32nm.v

# ==========================================
# Parâmetros de cada ferramenta
# ==========================================
VLOGAN_PARAMS = -full64 \
				-sverilog \
				-timescale=1ns/1ps \
				-kdb \
				+lint=all

VCS_PARAMS = -full64 \
			 -timescale=1ns/1ps \
			 -debug_access+all \
			 -kdb \
			 +notimingchecks \
             +nospecify

# ==========================================
# Verificação de sintaxe
# ==========================================
syntax:
	vlogan $(VLOGAN_PARAMS) $(RTL_FILES) $(TB_FILES)

# ==========================================
# Compilação / Elaboração
# ==========================================
compile: syntax
	vcs $(VCS_PARAMS) $(TOP)
# ==========================================
# Rodar simulação
# ==========================================
run: compile
	./simv

# ==========================================
# Abrir waveform no Verdi
# ==========================================
wave:
	verdi -ssf waves.fsdb &

# ==========================================
# Síntese
# ==========================================
synth:
	dc_shell -f $(SCRIPTS_DIR)/synth.tcl

# ==========================================
# Simulação pós síntese
# ==========================================
sim_netlist: clean_sim synth
	vlogan $(VLOGAN_PARAMS) +define+POST_SYNTH $(PKG_FILES) $(LIBRARY_FILE) $(NETLIST_FILE) $(TB_DIR)/minisoc_top_tb.sv
	vcs $(VCS_PARAMS) $(TOP) -o $(SIMV_POST_SYNTH)
	./$(SIMV_POST_SYNTH)

# ==========================================
# Limpeza da síntese
# ==========================================
clean_synth:
	rm -rf \
		./accumulator.ddc \
		./alib-52 \
		./default.svf \
		./work* \
		$(SCRIPTS_DIR)/*.rpt \
		$(SCRIPTS_DIR)/*.ddc \
		$(SCRIPTS_DIR)/*.db \
		$(SCRIPTS_DIR)/*_syn.v \
		$(NETLIST_DIR) \
		$(REPORTS_DIR)

# ==========================================
# Limpeza da simulação
# ==========================================
clean_sim:
	rm -rf \
		csrc \
		simv* \
		*.daidir \
		novas* \
		AN.DB \
		ucli.key \
		verdi* \
		DVEfiles \
		.vlogan* \
		*.fsdb \
		*.log \
		vfastLog

# ==========================================
# Limpeza total
# ==========================================
clean: clean_sim clean_synth

.PHONY: syntax compile run wave synth clean clean_sim clean_synth