#!/bin/sh
# Builds the simulator: sim/build.sh [gbc|gb|gbclink]   (default gbclink)
# Needs ghdl, verilator (5.x), g++, zlib, python3. The result is sim/build/<variant>/Vsim_top.
set -e
VARIANT=${1:-gbclink}
SIM=$(cd "$(dirname "$0")" && pwd)
SRC=$SIM/../src
OUT=$SIM/build/$VARIANT
mkdir -p "$OUT/vhdl" "$OUT/mif" "$OUT/src"

# 1. The VHDL parts (CPU, sound, speed control, savestates) become Verilog net lists.
#    Two things GHDL does not take as Quartus does are patched in the copies: the record
#    field "default" (a reserved word since VHDL-2008) and an attribute of an integer signal.
cd "$OUT/vhdl"
G=$SRC/gb
for f in $G/bus_savestates.vhd $G/reg_savestates.vhd $G/T80/T80_Pack.vhd $G/T80/T80_MCode.vhd \
         $G/T80/T80_ALU.vhd $G/T80/T80_Reg.vhd $G/T80/T80.vhd $G/T80/GBse.vhd $G/gbc_snd.vhd \
         $G/speedcontrol.vhd $G/gb_statemanager.vhd $G/gb_savestates.vhd; do
  sed -E -e 's/\bdefault\b/deflt/g' -e "s/dac_decay_timer'high/100/" "$f" > "$(basename "$f")"
done
GOPT="--std=08 -fsynopsys -fexplicit -frelaxed -Wno-hide -Wno-shared"
ghdl -a $GOPT bus_savestates.vhd reg_savestates.vhd T80_Pack.vhd T80_MCode.vhd T80_ALU.vhd \
     T80_Reg.vhd T80.vhd GBse.vhd gbc_snd.vhd speedcontrol.vhd gb_statemanager.vhd gb_savestates.vhd
# (.v2k: the net lists use names that are keywords in SystemVerilog)
for t in GBse gbc_snd speedcontrol gb_savestates; do
  ghdl --synth $GOPT --out=verilog $t > $t.v2k 2> $t.log
done
ghdl --synth $GOPT --out=verilog -gSoftmap_SaveState_ADDR=58720256 gb_statemanager > gb_statemanager.v2k 2> gb_statemanager.log
for t in GBse gbc_snd speedcontrol gb_savestates; do python3 "$SIM/fixnet.py" $t.v2k; done
python3 "$SIM/fixnet.py" gb_statemanager.v2k --param gb_statemanager Softmap_SaveState_ADDR

# 2. Memory init files
for m in $(find "$SRC" -name '*.mif'); do
  python3 "$SIM/mif2hex.py" "$m" "$OUT/mif/$(basename "$m" .mif).hex"
done

# 3. core_top with the variant's defines, as the build workflow sets them
DEFS=""
case $VARIANT in
  gbc)     ISGBC=1 ;;
  gb)      ISGBC=0 ;;
  gbclink) ISGBC=1; DEFS="+define+SIM_LINK2P" ;;
  *) echo "unknown variant $VARIANT"; exit 1 ;;
esac
sed -e "s/^\`define isgbc .*/\`define isgbc $ISGBC/" "$SRC/core/core_top.sv" > "$OUT/src/core_top.sv"
if [ "$VARIANT" = gbclink ]; then
  sed -i 's|^//`define link2p|`define link2p|' "$OUT/src/core_top.sv"
  grep -q '^`define link2p' "$OUT/src/core_top.sv" || { echo "link2p define not found"; exit 1; }
fi

# an initialised array of wires is beyond Verilator 5.020, a constant array is the same thing
sed -e "s|^wire \\[7:0\\] header_xor\\[52\\] = '{|localparam logic [7:0] header_xor[52] = '{|" "$G/mappers/rocket.sv" > "$OUT/src/rocket.sv"

# Verilator knows tristate pins only from continuous assignments: the SDRAM data pins, which
# sdram.sv drives from a clocked block, get an output register and an enable
sed -e 's|inout  reg \[15:0\] sd_data,|inout wire [15:0] sd_data,|' \
    -e "s|^\tsd_data <= 16'hZZZZ;|\tsd_data_oe <= 1'b0;|" \
    -e "s|if(mode\[1\]) sd_data <= din_r;|if(mode[1]) begin sd_data_o <= din_r; sd_data_oe <= 1'b1; end|" \
    -e "s|^reg \[3:0\] sd_cmd; .*|reg [3:0] sd_cmd; reg [15:0] sd_data_o; reg sd_data_oe = 0; assign sd_data = sd_data_oe ? sd_data_o : 16'hZZZZ;|" \
    "$G/sdram.sv" > "$OUT/src/sdram.sv"
grep -q sd_data_oe "$OUT/src/sdram.sv" || { echo "sdram.sv patch did not apply"; exit 1; }

# 4. Verilator
FILES="$SIM/sim_top.sv $SIM/models/ram_models.sv $SIM/models/fifo_models.sv $SIM/models/chip_models.sv
  $OUT/src/core_top.sv $SRC/core/core_bridge_cmd.v $SRC/apf/common.v
  $(ls $G/*.v $G/*.sv $G/mappers/*.v $G/mappers/*.sv | grep -v -e /rocket.sv -e /sdram.sv) $OUT/src/rocket.sv $OUT/src/sdram.sv
  $OUT/vhdl/GBse.v2k $OUT/vhdl/gbc_snd.v2k $OUT/vhdl/speedcontrol.v2k $OUT/vhdl/gb_savestates.v2k $OUT/vhdl/gb_statemanager.v2k"

cd "$OUT"
verilator ${VERILATOR_MODE:---cc --exe --build -j 0} -O3 --x-assign fast --x-initial fast --noassert \
  --top-module sim_top -Mdir "$OUT/obj" -o "$OUT/Vsim_top" \
  -Wno-fatal -Wno-WIDTH -Wno-UNOPTFLAT -Wno-CASEINCOMPLETE -Wno-PINMISSING -Wno-IMPLICIT \
  -Wno-TIMESCALEMOD -Wno-MULTIDRIVEN -Wno-CASEX -Wno-CASEOVERLAP -Wno-LATCH -Wno-COMBDLY \
  -Wno-INITIALDLY -Wno-BLKANDNBLK -Wno-UNSIGNED -Wno-CMPCONST -Wno-SELRANGE -Wno-ALWCOMBORDER \
  -Wno-MODDUP -Wno-PINCONNECTEMPTY -Wno-DECLFILENAME -Wno-UNUSED -Wno-UNDRIVEN -Wno-SYMRSVDWORD \
  -Wno-PROCASSWIRE -Wno-REALCVT -Wno-ASCRANGE -Wno-STMTDLY -Wno-ENUMVALUE -Wno-REDEFMACRO \
  +1364-2005ext+v2k -I"$G" -I"$SRC/core" \
  -CFLAGS "-O2 -std=c++17" -LDFLAGS "-lz" -MAKEFLAGS "OPT_FAST=-O3 OPT_SLOW=-O1" \
  $DEFS $VERILATOR_EXTRA $FILES "$SIM/sim_main.cpp"
echo "built $OUT/Vsim_top"
