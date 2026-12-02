#!/usr/bin/env bash
set -euo pipefail

magic_dir="$(cd "$(dirname "$0")" && pwd)"
repo_root="$(cd "$magic_dir/.." && pwd)"
tmp_dir="$(mktemp -d)"
trap 'rm -rf "$tmp_dir"' EXIT
cp "$magic_dir"/cells/*.mag "$tmp_dir/"

(
  cd "$tmp_dir"
  printf 'extract all\next2spice lvs\next2spice\nquit -noprompt\n' |
    magic -dnull -nocons -T "$magic_dir/SCN6M_DEEP.09.tech27" \
      nand2.mag > magic.log 2>&1
)
cp "$tmp_dir/nand2.ext" "$magic_dir/extracted/nand2.ext"
cp "$tmp_dir/nand2.spice" "$magic_dir/extracted/nand2_extracted.sp"

# MAGIC uses generic nfet/pfet names; map them to the project model names.
sed 's/ nfet / CMOSN /g; s/ pfet / CMOSP /g' \
  "$tmp_dir/nand2.spice" > "$tmp_dir/nand2_models.sp"
cat > "$tmp_dir/check.sp" <<EOF
.include $repo_root/spice/models/TSMC_180nm.txt
.include $tmp_dir/nand2_models.sp
VDD vdd 0 1.8
VA a 0 PWL(0n 0 3.9n 0 4n 1.8 8n 1.8)
VB b 0 PWL(0n 0 1.9n 0 2n 1.8 3.9n 1.8 4n 0 5.9n 0 6n 1.8 8n 1.8)
XDUT a b out vdd 0 nand2
CLOAD out 0 10f
.tran 1p 8n
.measure tran y00 find v(out) at=1n
.measure tran y01 find v(out) at=3n
.measure tran y10 find v(out) at=5n
.measure tran y11 find v(out) at=7n
.end
EOF
ngspice -b "$tmp_dir/check.sp" > "$tmp_dir/ngspice.log" 2>&1

for vector in y00 y01 y10 y11; do
  if ! grep -q "^${vector}[[:space:]]*=" "$tmp_dir/ngspice.log"; then
    cat "$tmp_dir/ngspice.log" >&2
    echo "Missing NGSPICE measurement: $vector" >&2
    exit 1
  fi
done
awk '
  /^y00[[:space:]]*=/ { if ($3 < 1.6) exit 1; seen00=1 }
  /^y01[[:space:]]*=/ { if ($3 < 1.6) exit 1; seen01=1 }
  /^y10[[:space:]]*=/ { if ($3 < 1.6) exit 1; seen10=1 }
  /^y11[[:space:]]*=/ { if ($3 > 0.2) exit 1; seen11=1 }
  END { if (!(seen00 && seen01 && seen10 && seen11)) exit 1 }
' "$tmp_dir/ngspice.log" || {
  cat "$tmp_dir/ngspice.log" >&2
  echo "Extracted NAND2 truth-table check failed" >&2
  exit 1
}

grep -E '^y(00|01|10|11)[[:space:]]*=' "$tmp_dir/ngspice.log"
echo "PASS: freshly extracted MAGIC NAND2 matches its truth table"
