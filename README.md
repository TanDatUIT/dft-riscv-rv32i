# DFT Engineer Intern Portfolio — RISC-V `RV32I` Full-Flow Cadence DFT + 4 Core Labs

Bộ dự án thực hành **Design for Testability (DFT)** gồm **1 đồ án nhỏ end-to-end trên CPU RISC-V `RV32I` (Cadence GPDK 45nm)** và **4 bài lab nền tảng** (Verilator 5.029 + QuestaSim 2021.2_1 + Yosys Formal). Toàn bộ số liệu dưới đây trích nguyên bản từ file log chạy thật, không ước lượng.

---

## 1. Cấu Trúc Dự Án

| Thư mục | Môi trường | Phạm vi & Kết quả kiểm chứng |
| :--- | :--- | :--- |
| **[`lab05_rv32i_cadence_dft/`](lab05_rv32i_cadence_dft/REPORT.md)** *(Đồ án chính)* | Server `asiclab` (`Genus 21.10`, `LEC 24.10 -xl`, `Innovus 21.19`, `Modus 23.12`, `Xcelium 24.03`) | `rv32i_core` (`1,536` FFs, 100 MHz, GPDK 45nm): **Baseline vs Full-Scan (`8×192`) vs Post-PnR Scan Reorder (`-89.85%` WL) vs Compressed Scan (`2×8→16×96`)** + Post-CTS Propagated-Clock Dual-Mode Setup/Hold Closure (**`1,255` `DLY1X1`**, **`0` Setup / `0` Hold vio**). |
| `lab01_drc_fix/` | Local (`Verilator 5.029` + `QuestaSim 2021.2_1`) | Chẩn đoán & sửa 4 lỗi Scan DRC (`divided clock`, `gated async reset`, `unbypassed ICG` với `TE = SE` giữ coverage `cg_en` lúc Capture, và `cross-clock skew +2ns` sửa bằng **Active-Low Lockup Latch**). |
| `lab02_mbist_marchc/` | Local (`Verilator` + `QuestaSim`) | Bộ điều khiển **MBIST March C- (`10N = 2,560 ops`)** cho SRAM `256×16`, kiểm chứng **9/9 chế độ bơm lỗi** (`CLEAN, SAF0, SAF1, TF_RISE, CFID_UP, CFID_DOWN, CFID_M4, CFID_M5, AF`) phủ đủ bước `M0..M5`. |
| `lab03_jtag_occ/` | Local (`Verilator` + `QuestaSim -assertdebug`) | **IEEE 1149.1 JTAG TAP** (`16/16` FSM states + SVA, `IDCODE`, `SAMPLE/PRELOAD` non-intrusive, `EXTEST`, `BYPASS`) + **Glitch-Free OCC At-Speed LOC** (`2` xung `5.00 ns = 200 MHz`, `0` glitch khi chuyển mạch 0-delay). |
| `lab04_oss_yosys_fault/` | Local (`Yosys` + Python + `QuestaSim`) | Tự viết engine chèn scan (`scan_stitch.py`, `27` FFs, netlist cổng nguyên thủy `-noexpr`), chứng minh **Yosys Formal LEC (`SE=0`: 100% EQUIVALENT)**, mô phỏng 3 pha ATE bắt lỗi `SA0` nội bộ qua `o_scan_out`. |

---

## 2. Góc Nhìn Kỹ Sư DFT Khi Đọc RTL `rv32i_core` → Chốt Hướng Đi

| Phân tích RTL (`rtl/rv32i_{core,regfile,alu}.v`) | Quyết định kiến trúc DFT | Kết quả thực đo |
| :--- | :--- | :--- |
| **`rv32i_regfile` (`992` DFF, 64.6% tổng FF):** viết bằng `reg` có async reset `i_resetn` + `enable` ghi, không phải hard SRAM macro. | 100% scannable, 0 nguồn `X`. Dùng **Muxed-Scan** + **Physical Scan Reordering** để tránh mạng dây scan rối khắp regfile. *(Giải thích area overhead `+18.84%` do tách MUX `enable` khỏi `SDFF`)*. | `100%` scannable, `0` DRC; Scan WL giảm **`-89.85%`** (`72.6 → 7.4 mm`). |
| **`rv32i_core` (`546` RTL DFF → `544` sau `seq_merge`):** `1` miền `posedge i_clk`, `1` async reset sơ cấp `i_resetn`, watchdog đồng bộ `i_soft_rst`; `reg_memwb_result[1:0]` trùng `reg_memwb_addr_lsb[1:0]`. | Khóa `SE=0` + bật `lec -xl -auto` xử lý `seq_merge`. Chạy **Dual-Mode MMMC** (Slow Setup + Fast Shift-Hold) và sửa Hold **Post-CTS** bằng cell `DLY1X1` (Setup trước → Hold sau). | LEC **`1,640/0`** mọi mốc; Post-CTS Prop **`0` Setup / `0` Hold** (`1,255 DLY1X1`). |
| **`rv32i_alu` (100% tổ hợp):** carry-chain cộng/trừ 33-bit + barrel shifter 64-bit tạo critical path sâu. | Chạy **Stuck-At + At-Speed Transition LOC (100 MHz)**; nén **XOR + `wide1` (`2×8 → 16×96`)** giảm chi phí máy đo ATE. | Stuck-At **`100%` / `99.99%`**, LOC **`96.43%`**, giảm **`6.50×` TDV**. |
| **Hướng mở rộng lên SoC (`rv32i_soc` có `2` SRAM macro):** SRAM là blackbox nguồn `X` không dùng Scan; ATE ngoài không cấp được xung nhanh. | Kết hợp **MBIST March C- (`lab02`)** + Shadow Wrapper chặn `X`, **JTAG TAP + OCC (`lab03`, lên ASIC dùng foundry `TLATNTSCA`/`CKMX2`)**, **Scan DRC/Lockup (`lab01`)** và **SDF GLS sau `routeDesign`**. | Toàn bộ khối bổ trợ (`Lab 01–04`) đã tự thiết kế & verify **PASS 100%**. |

---

## 3. Kết Quả Thực Đo Đồ Án Chính: `RV32I` Cadence DFT (GPDK 45nm)

| Hạng mục | Baseline (No DFT) | Full-Scan (`8×192`) | Post-PnR Reorder (`8×192`) | Compressed (`2×8→16×96`) |
| :--- | :---: | :---: | :---: | :---: |
| Flip-Flops / Scan DRC | `1,536` FFs (`2` `seq_merge`) | `1,536` (`100%` scan, `0` DRC) | `1,536` (`-89.85%` Scan WL) | `1,554` (`1,536` + `16` mask + `2` lockup) |
| Scan Data Pins | `0` | `16` (`8` SI + `8` SO) | `16` | **`4`** (`4.00×` ít chân hơn) |
| Cell Area (µm²) / Density | `19,161.918` (Ref) | `22,772.070` (`+18.84%`) | Pre-CTS `69.70%` · Post-CTS `72.70%` | `23,010.444` (`+20.08%` / `+1.05%` vs FS) |
| Setup / Shift Hold WNS | `+624.2 ps` / — | `+566.1 ps` / — | Post-CTS Prop: **`+16 ps` / `+20 ps` (`0` vio, `1,255 DLY1X1`)** | `+566.1 ps` (`0 ps` loss) / — |
| Conformal LEC (`SE=0`) | Reference RTL | `1,640` Eq / `0` Non-eq | `1,640` Eq / `0` Non-eq (Pre & Post-CTS) | `1,640` Eq / `0` Non-eq |
| Stuck-At (Static) ATCov | — | **`100.00%`** (`323` pat) | **`100.00%`** (`294` pat) | **`99.99%`** (`383` pat) |
| Transition LOC (Dynamic) | — | **`96.43%`** Active (`506` pat) | **`93.37%`** Active (`270` pat) | **`96.13%`** Active (`620` pat) |
| Total ATE Cycles | — | `163,260` (`830` tests) | `111,321` (`565` tests) | **`102,475`** (`1,011` tests, **`1.59×`**) |
| Scan-In TDV (`TVE-005`) | — | `1,279,488` bits (`159,936×8`) | `872,448` bits (`109,056×8`) | **`196,860` bits (`98,430×2`, `6.50×`)** |
| Xcelium 24.03 Serial GLS | — | PASS (`830/830`, `0` fail) | PASS (`565/565`, `0` fail) | PASS (`1,011/1,011`, `0` fail) |

*(Lưu ý minh bạch kỹ thuật: Xcelium GLS chạy ở chế độ Zero-Delay Serial Verification, timing được ký duyệt riêng qua Dual-Mode Multi-Corner MMMC STA; thiết kế Innovus dừng ở mức Post-CTS Pre-Route với `0.00%` eGR overflow và còn `3` net `max_tran` `-0.316 ns` chưa route chi tiết.)*

### Đồ Thị Đo Thật & Kết Quả Vật Lý Innovus (`rv32i_core`, GPDK 45nm)
![RV32I PPA, Coverage and ATE Savings](lab05_rv32i_cadence_dft/figures/plot_rv32i_ppa_atpg_ieee.png)
![Physical Scan Chain Reordering IEEE Plot](lab05_rv32i_cadence_dft/figures/plot_scan_reorder_ieee.png)
![Dual-Mode Post-CTS Shift-Hold Closure](lab05_rv32i_cadence_dft/figures/plot_rv32i_hold_closure_ieee.png)
![Real Innovus Silicon Layout Captures](lab05_rv32i_cadence_dft/figures/layout_innovus_real_comparison.png)

---

## 4. Waveform Mô Phỏng VCD Thật (Lab 01 & Lab 03 — QuestaSim 2021.2_1)

![Lab 01 Scan DRC and Active-Low Lockup Latch VCD Waveform](lab01_drc_fix/wave_lab01_drc_lockup.png)
![Lab 03 Glitch-Free OCC 200MHz At-Speed LOC VCD Waveform](lab03_jtag_occ/wave_lab03_occ_loc.png)

---

## 5. Log Nguyên Bản Từ `make all_local` & `parse_rv32i_summary.py`

```text
# Local Labs 01-04 (QuestaSim 2021.2_1 + Verilator 5.029 + Yosys, 26/12/2026)
[LAB01] BAD=0000 | NO_LOCKUP (+2ns skew)=1101 | GOOD (Active-Low Lockup)=1010 -> ALL TESTS PASSED! (0 errors)
[LAB02] 9/9 MBIST March C- modes (CLEAN, SAF0, SAF1, TF_RISE, CFID_UP, CFID_DOWN, CFID_M4, CFID_M5, AF), 2560 ops -> PASSED!
[LAB03] JTAG IDCODE=0x12345679, 16/16 FSM (0xFFFF), SVA 0 fail | OCC 2 pulses 5.00 ns (200 MHz), 0 glitches -> PASSED!
[LAB04] scan_stitch.py (27 FFs, -noexpr) | Yosys Formal LEC (SE=0): 100% EQUIVALENT | w_alu[0] SA0 caught on pattern #1 -> PASSED!

# Server vm1 — python3 lab05_rv32i_cadence_dft/scripts/parse_rv32i_summary.py
[baseline] FFs=1536 | Cells=5246 | Area=19161.918 um^2 | Setup WNS=+624.2 ps
[fullscan] FFs=1536 | Cells=6613 | Area=22772.070 um^2 (+18.84%) | Setup WNS=+566.1 ps | LEC=1640 Eq / 0 Non-eq
   Stuck-At (Static)   : ATCov=100.00% (Tested=61371/61414, Red=43, Untested=0)
   Transition LOC (Dyn): ATCov=96.43% | Global=86.77% (Tested=53249/55262, Untested=1970)
   Xcelium GLS         : 830/830 PASS | 163260 Total Cyc | 1311392 Cmp | 0 Fail | Scan-In TDV=1,279,488 bits (159,936 shift cyc x 8 SI)
[pnr] Post-PnR Innovus Reordered Netlist | LEC=1640 Eq / 0 Non-eq
   Stuck-At (Static)   : ATCov=100.00% (Tested=64403/64446, Red=43, Untested=0)
   Transition LOC (Dyn): ATCov=93.37% | Global=84.45% (Tested=54387/58294, Untested=3864)
   Xcelium GLS         : 565/565 PASS | 111321 Total Cyc | 901216 Cmp | 0 Fail | Scan-In TDV=872,448 bits (109,056 shift cyc x 8 SI)
[comp] FFs=1554 | Cells=6717 | Area=23010.444 um^2 (+20.08%) | Setup WNS=+566.1 ps | LEC=1640 Eq / 0 Non-eq
   Stuck-At (Static)   : ATCov=99.99% (Tested=61994/62064, Red=61, Untested=9)
   Transition LOC (Dyn): ATCov=96.13% | Global=86.47% (Tested=53623/55824, Untested=2158)
   Xcelium GLS         : 1011/1011 PASS | 102475 Total Cyc | 235346 Cmp | 0 Fail | Scan-In TDV=196,860 bits (98,430 shift cyc x 2 SI)
```

---

## 6. Hướng Dẫn Chạy Nhanh

```bash
# Chạy toàn bộ 4 bài Lab local (Verilator + QuestaSim 2021.2_1 + Yosys)
make all_local

# Chạy đồ án RV32I trên server Cadence vm1 (khi ở LAN trường)
cd lab05_rv32i_cadence_dft
./sync_vm1.sh push
vm1 'cd ~/Lab_DFT_RV32I && make baseline && make branch_a && make pnr lec_pnr modus_pnr xrun_pnr && make branch_comp && make hold_clean lec_hold_clean'
./sync_vm1.sh pull
```

Xem chi tiết báo cáo kỹ thuật & nhật ký debug 8 lỗi thật tại [`lab05_rv32i_cadence_dft/REPORT.md`](lab05_rv32i_cadence_dft/REPORT.md).
