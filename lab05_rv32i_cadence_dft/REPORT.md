# Báo Cáo Đồ Án DFT: Full-Flow Cadence DFT Trên CPU RISC-V `RV32I` (GPDK 45nm)

- **Thiết kế:** `rv32i_core` (RISC-V 32-bit pipeline 5 tầng `IF-ID-EX-MEM-WB`, `1,538` RTL FFs → `1,536` FFs sau `seq_merge`, `i_clk = 10 ns` / `100 MHz`).
- **PDK & Máy chạy:** Cadence GPDK 45nm (`slow_vdd1v0` `0.9V/125°C`, `fast_vdd1v0` `1.1V/0°C`) trên server `asiclab` (`vm1`), ngày đo `26/12/2026`.
- **Bộ công cụ:** `Genus 21.10`, `Conformal LEC 24.10 (-xl)`, `Innovus 21.19`, `Modus 23.12`, `Xcelium 24.03`.

---

## 1. Phân Tích RTL Dưới Góc Nhìn DFT & Định Hướng Kiến Trúc

Trước khi chạy công cụ EDA, kỹ sư DFT cần đọc cấu trúc RTL (`rtl/rv32i_{core,regfile,alu}.v`) để nhận diện phân bố thanh ghi, rủi ro DRC/X-source, đường critical path và từ đó chốt chiến lược DFT phù hợp:

### 1.1. Giải Phẫu RTL Theo Góc Nhìn DFT
| Khối RTL | Cấu trúc phần cứng | Ý nghĩa & Hệ quả DFT thực tế |
| :--- | :--- | :--- |
| **`rv32i_regfile.v`**<br>(`u_regfile`) | Mảng thanh ghi `31 × 32 = 992` DFF (`reg_rf[1:31]`, `x0` nối cứng `0`), có async reset `i_resetn` và tín hiệu ghi có điều kiện `i_wb_we && (i_wb_addr != 0)`. | Chiếm **64.6%** tổng số FF của lõi. Vì viết bằng DFF (không phải hard SRAM macro) nên **100% scannable**, không phát sinh nguồn `X`. Tuy nhiên, khi tổng hợp Baseline No-DFT, Genus tận dụng sẵn chân `SE/SI` của `SDFFRHQX1` (`1,323` ô) làm MUX giữ giá trị `enable`; khi bật Muxed-Scan, chân `SE/SI` phải nhường cho Scan Shift nên Genus phải tách MUX tổ hợp ra ngoài → giải thích gốc rễ mức area overhead `+18.84%`. |
| **`rv32i_core.v`**<br>(`p_pipeline`) | `546` RTL DFF qua 5 tầng `IF → ID → EX → MEM → WB`; dùng **1 miền clock duy nhất `posedge i_clk`**, **1 async reset sơ cấp `i_resetn`** (Primary Input) và **watchdog đồng bộ `i_soft_rst`** nằm trong nhánh `else if`. | **0 lỗi Scan DRC** (không clock chia nội bộ, không gated async reset, không inferred latch). Tại dòng `511` & `515`, `reg_memwb_result[1:0]` và `reg_memwb_addr_lsb[1:0]` cùng chốt `reg_exmem_result[1:0]` → Genus tự **sequential merge** 2 FF còn `544` FF (`992 + 544 = 1,536` FFs) — đây là nguyên nhân trực tiếp cần bật `lec -xl` + `-auto` ở bước Formal LEC. |
| **`rv32i_alu.v`**<br>(`u_alu`) | **100% tổ hợp (`0` FF)**: chia sẻ bộ cộng/trừ 33-bit (`ADD/SUB/SLT/SLTU`) và bộ dịch phải 64-bit đảo bit dây (`SLL/SRL/SRA`). | Tạo nón logic tổ hợp sâu nhất từ `ID/EX → EX/MEM` và đường forwarding về `reg_pc_reg[31]/D`. **Bắt buộc chạy At-Speed Transition Delay (LOC 100 MHz)** vì lỗi trễ trên carry-chain 33-bit hoặc barrel shifter sẽ lọt qua kiểm thử Stuck-At. |

### 1.2. Hướng Đi & Chiến Lược DFT Được Chốt Từ Phân Tích RTL
1. **Cấp Core hiện tại (`rv32i_core`, `1,536` FFs — đã triển khai và nghiệm thu 100%):**
   - **Kiến trúc Scan:** Chọn **Muxed-Scan (`SDFFRHQX1`)** chia `8` chuỗi cân bằng `× 192` FF (`Full-Scan`), sau đó đánh giá mở rộng **XOR Scan Compression (`2` kênh ngoài × `8` → `16` chuỗi nội bộ `× 96` FF)** kèm `wide1` X-masking + auto negative-edge lockup latch để cắt mạnh chân I/O (`4×`), chu kỳ ATE (`1.59×`) và Scan-In TDV (`6.50×`) chỉ với `+1.05%` diện tích.
   - **Kiểm thử lỗi:** Chạy đủ 3 tập vector `Flush + Stuck-At + At-Speed Transition LOC` trên Modus 23.12 và xác minh Zero-Delay Serial GLS bằng Xcelium 24.03.
   - **Physical & Sign-Off STA:** Vì `992` FF regfile + `544` FF pipeline trải rộng toàn die, bắt buộc chạy **Innovus Physical Scan Reordering** (`ScanDEF`) và ký duyệt **Dual-Mode Multi-Corner MMMC** (Slow Setup 100 MHz + Fast Shift-Hold 20 MHz với cell trễ `DLY1X1` sau CTS trên propagated clock thật), kiểm chứng Conformal LEC ở mọi mốc biến đổi netlist.
2. **Hướng mở rộng lên cấp SoC (`rv32i_soc` khi ghép thêm `2` macro `sram_2k_macro` + ngoại vi):**
   - **Xử lý Hard Macro SRAM:** Bọc **MBIST March C-** (đã thiết kế & kiểm chứng 9/9 lỗi ở `lab02_mbist_marchc`) và chèn **Bypass/Shadow Wrapper** chặn nguồn `X` từ `rdata` của SRAM trước khi đi vào cây XOR Compactor.
   - **Điều khiển tập trung & At-Speed nội chip:** Gắn **IEEE 1149.1 JTAG TAP + Glitch-Free OCC** (đã thiết kế ở `lab03_jtag_occ`; khi lên ASIC thay negedge-FF/AND bằng foundry ICG `TLATNTSCA` + `CKMX2`) để điều phối Testmode/MBIST qua 4–5 chân JTAG và cấp xung đôi Launch–Capture trực tiếp từ PLL.
   - **Sign-Off trước Tapeout:** Bổ sung `routeDesign` (đóng sạch `3` net `max_tran` Pre-Route) → **SDF Back-Annotated Xcelium GLS** và kiểm soát công suất dịch chuỗi (Low-Power Shift / IR-Drop aware ATPG).

---

## 2. Bảng So Sánh Kết Quả Đo Thật (100% Từ Log Gốc)

| Hạng mục | Baseline (No DFT) | Nhánh A: Full-Scan (`8×192`) | Nhánh B: Post-PnR (`8×192`) | Nhánh C: Compressed (`2×8→16×96`) |
| :--- | :---: | :---: | :---: | :---: |
| Flip-Flops / Scan DRC | `1,536` FFs (`2` `seq_merge`) | `1,536` (`100%` scan, `0` DRC) | `1,536` (`-89.85%` Scan WL) | `1,554` (`1,536` + `16` mask + `2` lockup) |
| Scan Data I/O Pins | `0` | `16` (`scan_in/out_0..7`) | `16` | **`4`** (`scan_in/out_0..1`, `4.00×` ít hơn) |
| Cell Area (µm²) / Util | `19,161.918` (Ref) | `22,772.070` (`+18.84%`) | Pre-CTS `69.70%` · Post-CTS `72.70%` | `23,010.444` (`+20.08%` / `+1.05%` vs FS) |
| Setup / Shift Hold WNS | `+624.2 ps` / — | `+566.1 ps` / — | Pre-CTS `+2 ps` · Post-CTS Prop **`+16 ps` / `+20 ps` (`0` vio)** | `+566.1 ps` (`0 ps` loss) / — |
| Conformal LEC (`SE=0`) | Reference RTL | `1,640` Eq / `0` Non-eq | `1,640` Eq / `0` Non-eq (Pre & Post-CTS) | `1,640` Eq / `0` Non-eq (`18` comp unreach.) |
| Stuck-At (Static) ATCov | — | **`100.00%`** (`61,371/61,414`, `323` pat) | **`100.00%`** (`64,403/64,446`, `294` pat) | **`99.99%`** (`61,994/62,064`, `383` pat) |
| Transition LOC (Dynamic) | — | **`96.43%`** Active / `86.77%` Global (`506` pat) | **`93.37%`** Active / `84.45%` Global (`270` pat) | **`96.13%`** Active / `86.47%` Global (`620` pat) |
| Total ATE Cycles | — | `163,260` (`830` tests) | `111,321` (`565` tests) | **`102,475`** (`1,011` tests, **`1.59×`**) |
| Scan-In TDV (`TVE-005`) | — | `1,279,488` bits (`159,936×8`) | `872,448` bits (`109,056×8`) | **`196,860` bits (`98,430×2`, `6.50×`)** |
| Xcelium 24.03 Serial GLS | — | PASS (`830/830`, `0` / `1.31M` cmp) | PASS (`565/565`, `0` / `901k` cmp) | PASS (`1,011/1,011`, `0` / `235k` cmp) |

![RV32I PPA, Coverage and ATE Cost Comparison](figures/plot_rv32i_ppa_atpg_ieee.png)

> **Giải thích kỹ thuật về 2 con số đáng chú ý:**
> - **Tại sao Post-PnR Transition LOC giảm từ `96.43%` xuống `93.37%`?** Không phải do Scan Reordering (vì **LOC** giữ `SE=0` suốt 2 xung Launch–Capture nên thứ tự chuỗi scan không giới hạn cặp vector $V_1 \to V_2$ như LOS). Nguyên nhân thực tế trong log: netlist `rv32i_post_place_dft.v` tăng từ `6,613 → 7,331` cell (`+737` buffer/inverter `FE_OFC*` và cổng tái cấu trúc `FE_RC*`), làm tổng lỗi động active tăng `55,262 → 58,294`; nón logic phức tạp hơn khiến Modus chạm ngưỡng backtrack (`ATPG Aborted` tăng từ `50 → 1,158` và `Ucn` tăng `66 → 813`), dù số lỗi động bắt được tuyệt đối thực chất tăng (`53,249 → 54,387`).
> - **Phạm vi kiểm chứng Xcelium GLS:** Mô phỏng serial gate-level không kèm SDF (Zero-Delay Verification) nhằm xác nhận 100% đúng giao thức chuỗi scan, compactor và tính đúng logic của toàn bộ pattern ATPG; phần timing Setup/Hold ở 2 góc PVT được ký duyệt độc lập qua Dual-Mode MMMC STA trên Innovus.

---

## 3. Trích Đoạn Log Gốc Nguyên Bản (`Genus → LEC → Modus → Xcelium`)

```text
# 1. reports/dft/dft_rules_fullscan.rpt (Genus 21.10-p002_1)
Detected 0 DFT rule violation(s)
Total number of Test Clock Domains: 1
  DFT Test Clock Domain: i_clk (Positive edge) has 1538 registers
Percentage of total registers that are scannable: 100%

# 2. reports/dft/lec_dft.log (Conformal Ultra 24.10-s300, SE=0, -auto)
Compared points      PO     DFF       Total
Equivalent           104    1536      1640

# 3. logs/modus_fullscan.log vs logs/modus_comp.log (Modus 23.12-s005_1)
[FULLSCAN] Total Static  ATCov=100.00% (Tested=61371/61414, Redund=43, Untest=0) | Scan Cycles=159,936
[FULLSCAN] Total Dynamic ATCov= 96.43% Global=86.77% (Tested=53249/55262, Untest=1970)
[COMPRESS] Total Static  ATCov= 99.99% (Tested=61994/62064, Redund=61, Untest=9: Ud=2, Uxs=2, Aborted=5) | Scan Cycles=98,430
[COMPRESS] Total Dynamic ATCov= 96.13% Global=86.47% (Tested=53623/55824, Untest=2158)

# 4. logs/xrun_{fullscan,pnr,comp}.log (Xcelium xrun 24.03-s013)
[FULLSCAN]    Total Cycles: 163260 | Total Tests:  830 | Failed: 0 | Good Compares: 1311392 | Miscompares: 0
[POST-PNR]    Total Cycles: 111321 | Total Tests:  565 | Failed: 0 | Good Compares:  901216 | Miscompares: 0
[COMPRESSION] Total Cycles: 102475 | Total Tests: 1011 | Failed: 0 | Good Compares:  235346 | Miscompares: 0
```

---

## 4. Phân Tích Vật Lý: Scan Reordering (`-89.85%` WL) & Dual-Mode Shift-Hold Closure

### 4.1. Giảm Chiều Dài Dây Scan Qua Innovus Scan Reordering
Từ tọa độ thực tế trong `outputs/dft/rv32i_post_place.def` (`218.0 × 216.41 µm`) đối chiếu giữa `rv32i_fullscan.scandef` (thứ tự logic của Genus) và `rv32i_reordered.scandef` (thứ tự vật lý sau `place_opt_design -place_global_reorder_scan true`):
- **Trước reorder:** `72,606.72 µm` (Max hop `151.93 µm`).
- **Sau reorder:** `7,369.40 µm` (Max hop `99.62 µm`) → **giảm `-65,237.32 µm` (`-89.85%`, ngắn hơn `9.85×`)**.

![Physical Scan Chain Reordering](figures/plot_scan_reorder_ieee.png)

### 4.2. Dual-Mode MMMC Post-CTS Hold Closure Với Propagated Clock Thật & `1,255` Cell `DLY1X1`
- **Thử nghiệm 1 — Chẩn đoán tràn mật độ (`work_pnr`, `65%` util, hold uncertainty `250 ps` func / `200 ps` shift):** Sau CTS, đường `Q→SI` ngắn nhất ở `view_shift_hold` vi phạm **`-129 ps`** (và đường functional ngắn nhất ở `view_func_hold` vi phạm **`-150 ps`**; tổng hợp cả hai view là `3,064` paths = `1,536` func + `1,528` shift, `TNS = -381.565 ns`). Chạy `optDesign -postCTS -hold` kéo Hold TNS giảm `-56.0%` (`-167.935 ns`) rồi chạm trần mật độ `95.04%`.
- **Thử nghiệm 2 — Quy trình Sign-Off chuẩn (`make hold_clean`, `55%` util, đặt đủ `222` chân I/O bằng `editPin`, giữ `set_propagated_clock [all_clocks]` sau CTS, `100 ps` post-CTS hold margin cho OCV/jitter, chạy `optDesign -postCTS` trước → `optDesign -postCTS -hold` sau cùng với `DLY1X1..DLY4X1`):**
  - Trước Hold-Fix (`Post-CTS`, propagated clock thật): `Hold WNS = -27 ps`, `TNS = -26.035 ns`, `1,349 / 3,184` paths, Density `61.56%`.
  - Sau Hold-Fix (`1,255` cell `DLY1X1` chèn thật vào đường `Q → SI` và reg2reg ngắn): **Hold WNS = `+20 ps` (`0 / 3,184` vi phạm)**, **Setup WNS = `+16 ps` (`0 / 1,640` vi phạm)**, Density `72.70%`, `0.00%` eGR overflow (`0` `max_cap`, `0` `max_fanout`, còn `3` net / `6` term `max_tran` `-0.316 ns` ở mức Pre-Route), và **Post-CTS Conformal LEC `1,640` Eq / `0` Non-eq**.

```text
# reports/pnr_clean/shift_hold_after.rpt (Innovus 21.19 — Propagated Clock + DLY1X1)
Path 1: MET Hold Check with Pin u_regfile_reg_rf_reg[10][3]/CK (view_shift_hold, Fast 1.1V/0C)
  + Clock Network Latency (Prop)  -0.000   |  Uncertainty: +0.100  |  Hold: -0.013  -> Required: 0.087 ns
  | u_regfile_reg_rf_reg[7][20]      | CK ^ -> Q v | SDFFRHQX1 | 0.062 | Arrival: 0.062 |
  | FE_PHC2737_u_regfile_reg_rf_7_20 | A v -> Y v  | DLY1X1    | 0.045 | Arrival: 0.107 |
  | u_regfile_reg_rf_reg[10][3]      | SI v        | SDFFRHQX1 | 0.000 | Slack  : +0.020 ns (MET) |

# reports/pnr_clean/timing_hold_after & timing_setup_after (PreRoute Post-CTS)
Hold  mode: WNS = +0.020 ns | TNS = 0.000 ns | Violating Paths = 0 / 3184 (1,255 DLY1X1 inserted)
Setup mode: WNS = +0.016 ns | TNS = 0.000 ns | Violating Paths = 0 / 1640 | DRVs: max_cap=0, max_tran=3(6) -0.316ns
Density: 72.701% | Routing Overflow (eGR): 0.00% H and 0.00% V | Post-CTS LEC: 1640 Eq / 0 Non-eq
```

![Dual-Mode Post-CTS Hold Closure Progression](figures/plot_rv32i_hold_closure_ieee.png)
![Real Innovus Silicon Layout Captures](figures/layout_innovus_real_comparison.png)

---

## 5. Nhật Ký 8 Lỗi Thực Chiến Đã Gặp & Cách Xử Lý

| # | Lỗi thật trên tool | Nguyên nhân gốc | Cách sửa đã kiểm chứng |
| :-: | :--- | :--- | :--- |
| 1 | Genus Tcl: `invalid command name "GENUS"` | Ngoặc vuông `[...]` trong `puts "..."` bị hiểu là gọi lệnh Tcl; `genus -batch` vẫn trả exit code `0`. | Thoát `\[...\]` và kiểm tra chuỗi `DONE` trong log. |
| 2 | Conformal LEC: `422 Non-equivalent`, `2 Golden Not-mapped` (`reg_memwb_result_reg[1:0]`) | `rv32i_core.v:511,515` có 2 cặp FF trùng nguồn nên Genus tự `seq_merge` (`1,538→1,536` FF). | Chạy `lec -xl` + `set flatten model -seq_constant / -hier_seq_merge / -balanced_modeling` + `set analyze option -auto` → `1,640 Eq / 0 Non-eq`. |
| 3 | Genus `DFT-200`: `-mask wide` không hợp lệ | Genus 21.1 yêu cầu `wide0 | wide1 | wide2`. | Dùng `-mask wide1` → Genus tự sinh `COMPACTOR` (`16` mask FFs) + `2` `dft_lockup_latch_neg_edge`. |
| 4 | Genus `write_dft_atpg` thiếu `COMPRESSION.pinassign` | Mặc định chỉ sinh `FULLSCAN.pinassign` (chế độ bypass). | Thêm cờ `-compression` vào `write_dft_atpg` → tự sinh đủ 32 chân `CHI/CHO`, `-CME`, `-CML`. |
| 5 | Modus `TFW-902`: `-TESTMODE` rỗng | Binary `modus` tự xóa biến môi trường tên `TESTMODE` khi khởi động. | Đổi biến sang `MODUS_TESTMODE=COMPRESSION` → dựng đủ 16 chuỗi nén. |
| 6 | Innovus `IMPOPT-3319`: cấm `optDesign -preCTS -hold` & density chạm `95.04%` | Hold chỉ sửa sau CTS; `65%` util + `200/250 ps` margin làm tràn buffer thường. | Chạy sau CTS với `55%` util + `editPin` đặt 222 chân I/O + cell `DLY1X1..DLY4X1`. |
| 7 | Innovus `update_constraint_mode` sau CTS làm rơi clock về `Ideal` (`0 ps` skew) | Nạp lại SDC chứa `create_clock` mà quên `set_propagated_clock [all_clocks]` khiến clock mất độ trễ cây thật. | Ghi tường minh `set_propagated_clock [all_clocks]` trong `postcts_hold_uncert.sdc` và xác nhận `Clock Network Latency (Prop)` trong `report_timing`. |
| 8 | Chạy `optDesign -postCTS` (Setup) SAU `optDesign -postCTS -hold` xóa sạch `1,238/1,240` cell `DLY1X1` | Pha Area Reclaim của Setup opt tự gỡ các delay cell không phục vụ Setup, làm vỡ lại `1,346` đường Hold. | Đảo đúng thứ tự sign-off: **`optDesign -postCTS` (Setup) TRƯỚC → `optDesign -postCTS -hold` SAU CÙNG** → giữ nguyên `1,255` `DLY1X1`, đạt **`0` Hold / `0` Setup vio**. |
