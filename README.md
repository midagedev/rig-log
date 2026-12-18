# rig-log

워크스테이션 한 대와 DGX Spark 한 대의 빌드 로그다. 이 하드웨어로 실제로 무엇을 할 수 있는지, 측정한 것만 적는다. 대규모 언어 모델이 먼저고 영상·이미지·오디오가 뒤따른다.

숫자는 전부 이 기계에서, 적힌 날짜에 잰 것이다. 도출한 값은 도출했다고 밝히고, 틀린 기록은 지우지 않고 선을 그어 정정한다. 미출시 모델을 맞지 않는 하드웨어에서 돌리면 남이 테스트하지 않은 경로를 밟게 되는데, 그렇게 찾은 결함을 업스트림에 돌려보내는 것이 이 로그의 나머지 절반이다([`docs/upstream-contributions.md`](docs/upstream-contributions.md)).

기록은 하루 한 파일로 [`log/`](log)에 있다. 모델·엔진별 속도표는 [`docs/engine-rates.md`](docs/engine-rates.md)다. 리포 안은 한국어로 쓰고, 리포를 나가는 글(업스트림 이슈·PR 본문, 업스트림이 읽을 코드 주석)은 영어로 쓴다.

![두 카드와 시스템 RAM에 걸쳐 51 tok/s로 디코딩하는 Qwen3.8-Flash-Next](assets/qwen38-flash-next-q4kxl-1stream-tail-0.2.3-5.gif)

*Qwen3.8-Flash-Next UD-Q4_K_XL(103.7 GiB)이 draft 모델 없이 **51.0 tok/s**로 디코딩하는 장면이다. 3090에 20.5 GiB, A6000에 46.6 GiB, 시스템 RAM에 39.7 GiB가 올라가 있다. 실행의 닫는 구간을 앞에서 잘라 냈고 길이를 줄이지 않았다. [toktape](https://github.com/midagedev/toktape) `0.2.3-5-g9bf4e52`로 녹화했다. [기록](log/2026-09-16.md#qwen38-flash-next-and-coder-next)*

## 기계

현재 상태다. 바뀐 이력은 [`docs/machine-changes.md`](docs/machine-changes.md)에 있다. 두 기계의 수치는 한 표에 섞지 않는다. 표가 기계를 밝히지 않으면 워크스테이션이다.

### 워크스테이션

| | |
|---|---|
| CPU | AMD Ryzen Threadripper PRO 5975WX, 32 cores / 64 threads. Boost disabled, no clock cap |
| Memory | 256 GB DDR4-3600 at DRAM 1.30 V — 32 GB × 8, all 8 channels, Samsung M378A4G43AB2-CWE 2Rx8 UDIMM, **non-ECC** |
| Measured memory read | **147.7 GB/s** (32-thread, 8 GiB read probe); 230.4 GB/s theoretical. A second probe reads 144.8, the one toktape's host percentages use |
| GPU | NVIDIA GeForce RTX 5090, 32 GB, bus 01, 600 W default limit (since 2026-11-16; the A6000 and 3090 before it are in [`docs/machine-changes.md`](docs/machine-changes.md)) |
| Device order | **By UUID, never by slot**, one card or several. Runners source [`configs/gpu-order.env`](configs/gpu-order.env), which names the 5090; `nvidia-smi` ignores it and takes `-i <UUID>` |
| Board | ASUS Pro WS WRX80E-SAGE SE WIFI |
| Storage | Samsung 980 PRO 2 TB NVMe (root) + Phison E18 4 TB NVMe (`/models`) + 18 TB 7200 rpm SATA HDD 넷(Seagate Exos X18 둘, WD Ultrastar DC HC550 둘, 모두 중고). 디스크마다 6:12로 나눠 앞 6 TB 넷은 RAID0 `/data`(XFS, 22 TB), 뒤 12 TB 넷은 RAID5 `/vault`(ext4, 33 TB). `/data` 파일 읽기 **771 MB/s**(2026-12-18, [측정](log/2026-12-18.md#hdd-four)) |
| Case / Power | 3RSYS T840 / Super Flower Leadex Platinum SF-2000F14HP, 2000 W |
| Cooling | ARCTIC Freezer 4U-M on CPU_FAN. Case fans are wired to the PSU, so all six `CHA_FAN` channels read `Disabled`; fan RPM and slot temperatures only via the BMC (`ipmitool sdr type fan`, `sdr type temperature`) |
| Network | Intel X550 10GbE 포트 f0이 LAN, f1은 비어 있다. ConnectX-5 Ex(MCX516A-CDAT, Gen4 x16) 포트 1이 Spark와 100GbE 직결, 커널 내장 `mlx5_core`(2026-11-24, [측정](log/2026-11-24.md#cx-link)) |
| OS | Ubuntu 24.04, kernel parameter `pci=realloc=off` |

지금도 유효한 함정이 다섯 있다. `pci=realloc=off`가 없으면 칩셋 USB가 `xhci init -16`으로 죽고 10GbE 포트가 내려간다(`pci=nocrs`는 USB를 살리는 대신 NVIDIA 드라이버를 깨뜨린다). X550 10GbE 포트는 GRO·TSO·GSO·LRO를 끄기 전에는 지속 부하에서 `Tx Unit Hang`을 낸다. 섀시 팬은 커브를 걸 수 없고, 하나가 죽어도 보이지 않는다. PSU 공개 스펙은 ATX12V 2.2 / EPS12V라 네이티브 12V-2x6 커넥터가 없다(벤더 시트에서 읽은 것이다). 그래서 5090은 카드 동봉 어댑터(8핀 4개 → 12V-2x6)로 물렸고, 카드는 이를 600 W 한도로 읽었다(2026-11-17). HDD 넷은 보드의 ASMedia ASM1061 두 개(PCIe 2.0 x1, 디스크 둘씩)에 물려 있고, NCQ 쓰기 중에 한 컨트롤러가 멈춰 디스크 둘이 떨어진 뒤로 큐 깊이를 1로 묶어 쓴다([기록](log/2026-12-18.md#asm1061-hang)). 칩셋 SATA 포트 넷은 비어 있다.

~~지속 부하에서 A6000이 86–87 °C를 유지하고 `SW Thermal Slowdown`이 약 100% 시간 켜져 있으니, duty cycle 100%인 작업은 시작하기도 전에 스로틀링 상태다.~~ 2026-09-16 선 그음: 팬 속도를 증인에 넣지 않고 쓴 문장이었다. 87 °C는 카드 자체 목표 84 °C보다 5 °C 위일 뿐이고, 원인은 카드 팬 커브가 100%에 닿기까지 3.7분 걸리는 데 있다. ~~GPU 팬은 NVML로 제어한다([`tools/gpu-fan-curve.py`](tools/gpu-fan-curve.py), [측정](log/2026-09-16.md#diffusion-first-run-and-three-regimes)).~~ 2026-11-16 정정: 카드 교체와 함께 NVML 팬 커브 서비스를 내렸고, 5090은 카드 자체 곡선으로 돈다. 2분 gpu_burn에서 최고 70 °C, 팬 40 %였다.

### DGX Spark

2026-11-03에 들어왔다(중고). 사무실 네트워크에 있고 Tailscale SSH로 붙는다. [도착과 점검](log/2026-11-03.md#spark-arrival)

| | |
|---|---|
| SoC | NVIDIA GB10: Cortex-X925 10 + Cortex-A725 10 (SMT 없음), GPU `sm_121` |
| Memory | 128 GB LPDDR5x unified, `MemTotal` 127.6 GB. 헤드리스에서 `MemAvailable` **125.2 GB**. `nvidia-smi`는 메모리를 `Not Supported`로 보이니 `/proc/meminfo`로 읽는다 |
| Measured memory read | GPU **259.0 GB/s** (16 GiB, 스펙 273의 95 %), CPU 20스레드 105.8 GB/s. 둘이 같이 읽으면 합이 GPU 혼자일 때와 같다([점검](log/2026-11-03.md#spark-health)) |
| GEMM | cuBLAS 8192³ BF16 105.2 / FP16 105.8 / TF32 44.4 TFLOP/s |
| Storage | Samsung MZALC4T0HBL1 4 TB NVMe, PCIe Gen5 x4. fio 순차 읽기 **14.89 GB/s**, 4K QD32 585k IOPS([측정](log/2026-11-03.md#spark-nvme-read)) |
| Network | 인터넷은 Realtek 10GbE 유선(공유기에 1 Gb/s로 링크, HF 다운로드 실측 101–117 MB/s), Wi-Fi는 예비. ConnectX-7 포트 0이 워크스테이션과 100GbE 직결(2026-11-24, 양방향 98–99 Gb/s, RDMA 64 B 왕복 1.25 µs, [측정](log/2026-11-24.md#spark-cx7-hotplug)). 포트 1은 케이블이 없다 |
| OS | DGX OS 7.6.0, Ubuntu 24.04.4, 커널 7.0.0-1024-nvidia, 드라이버 580.178.04, CUDA 13.0. 헤드리스(`multi-user.target`), 절전 타깃 mask |

함정이 넷 있다. 케이블 없는 ConnectX-7은 부팅 직후 `cx7-pcie-hotplug`가 버스에서 내리고 그때 PCIe 정정 오류 8건이 찍힌다(부하로 늘지 않는다). NVIDIA의 OTA 펌웨어 점검이 부른 `mstflint`가 `mstflint_access` 모듈에서 커널 oops를 내 Spark가 재부팅된 적이 있다([기록](log/2026-11-24.md#spark-mstflint-oops)). 실행 중에 케이블을 꽂아 hot-add된 CX-7은 송신이 14 Gb/s에 묶였다. 케이블을 꽂거나 바꾼 뒤에는 재부팅한다([기록](log/2026-11-24.md#spark-cx7-hotplug)). unified memory라 페이지 캐시가 GPU 할당과 다투므로 모델 로드 전에 `drop_caches`를 한다. 드라이버는 공식 업데이트 경로상 580이고, bloomery의 Spark 문서 수치는 595.84에서 쟀다.

## 속도

워크스테이션에서 잰 값이다. 전체 표는 [`docs/engine-rates.md`](docs/engine-rates.md).

| 모델 | 조건 | 디코드 | 기록 |
|---|---|---:|---|
| DeepSeek-V4.1-Flash, 서빙 프로파일 + DSpark draft | ik_llama.cpp, warm | 25.05 tok/s | [09-16](log/2026-09-16.md#every-kept-model-re-verified) |
| Qwen3.8-Flash-Next 125B UD-Q4_K_XL, draft 없음 | 양 카드 + 시스템 RAM | 51.1 tok/s | [09-16](log/2026-09-16.md#qwen38-flash-next-and-coder-next) |
| Qwen3-Coder-Next IQ4_XS | A6000 단독, 컨텍스트 32k | 133 tok/s | [09-16](log/2026-09-16.md#qwen38-flash-next-and-coder-next) |
| Qwen3.6-35B-A3B UD-Q6_K, 1스트림 | ik / mistral.rs | 129 / 111 tok/s | [09-17](log/2026-09-17.md#a-rust-engine-on-the-same-card) |
| 같은 모델, 8스트림 합계 | ik / mistral.rs | 152 / 324 tok/s | [09-17](log/2026-09-17.md#b-where-the-four-stream-gap-actually-is) |
| GLM-5.3-Flash | ik, expert 10층 온카드 / ExLlamaV3 `-mcs 195` | 18.7 / 22.2 tok/s | [09-15](log/2026-09-15.md#glm-5.3-flash-first-run) |
| MiMo-V2.6-Flash MXFP4 | mainline, expert 16층 GPU·31층 RAM | 24.0 tok/s | [09-22](log/2026-09-22.md#l-mimo-v2.6-flash-on-two-cards-and-ram) |
| DeepSeek-V4.1-Flash 첫 가동, engram 84 GB는 NVMe에 | mainline llama.cpp | 20 tok/s | [09-12](log/2026-09-12.md#deepseek-v41-first-run) |
| DeepSeek-V4.1-Flash 공개 Q3_K_M, 깊이 6 | bloomery, A6000 + 시스템 RAM (llama.cpp PR #28696 22.75) | 29.66 tok/s `[cpu-busy]` | [09-28](log/2026-09-28.md#v41-release) |
| 같은 모델, 채팅 사용 프로필 | bloomery, 양 카드 + 시스템 RAM | 36.0–45.5 tok/s | [09-29](log/2026-09-29.md#chatlist-clip) |
| Qwen3.6-35B-A3B Q4_K_M, 깊이 6 | bloomery, A6000 단독 (llama.cpp 163.8, mistral.rs 114.5) | 204.4 tok/s | [09-28](log/2026-09-28.md#q36-release) |

## 기록 색인

하루 한 행이다. 상세는 날짜 파일이 진다. 색인이 기록을 요약하려 들면 색인이 자란다 — 이 표는 한 번 2,569자까지 자란 적이 있다.

| 날짜 | 무엇이 판명됐나 |
|---|---|
| [09-11](log/2026-09-11.md) | 284 B 모델을 두 카드와 호스트 RAM에 나눠 **29 tok/s**. 값을 가른 것은 GPU에 올린 expert 층 수가 아니라 추측 디코딩 깊이였다 |
| [09-12](log/2026-09-12.md) | 347 GB 중 84 GB를 드라이브에 둔 채 **20 tok/s**. 10분마다 하드리셋하던 BMC 워치독, 캐시만 재던 디스크 벤치(지속 쓰기 하한 3.70 대 1.47 GB/s), 이사와 SSD가 겹친 20시간 단절 |
| [09-13](log/2026-09-13.md) | V4.1을 ik_llama.cpp에 이식해 PPL **2.2258** 대 오라클 2.2438. CPU only 디코드는 ik 9.80 대 mainline 7.98 tok/s. engram 테이블을 Q8_0로 되돌리면 PPL 6% 개선 |
| [09-14](log/2026-09-14.md) | ik 격차 20%는 engram 행 페이지 폴트였다(첫 패스 13.6 → 18.4 tok/s). 짧은 프롬프트 프리필은 expert 166 GB를 매번 버스로 복사한 탓. 공랭 교체, 메모리 3200 → 3600으로 읽기 **131.2 → 147.7 GB/s** |
| [09-15](log/2026-09-15.md) | `-ub 1024 → 4096`이 11.9k 프리필을 ik에서 2.11배. 한 카드에 드는 모델이 132 tok/s에서 안 움직이는 상한. GLM-5.3-Flash 첫 숫자, V4.1 이식을 PR 둘로 분할 |
| [09-16](log/2026-09-16.md) | 슬롯 이동으로 PCIe 에러 0, 3090을 빼도 디코드 손실 **3% 미만**. Qwen 125B가 draft 없이 51 tok/s. 첫 디퓨전이 드러낸 세 체제, 3.7분 늦게 도착하는 팬 커브, V4.1 tool-call 태그 업스트림 버그 |
| [09-17](log/2026-09-17.md) | 프롬프트 캐시가 13k 접두사에서 깨지던 원인(파서 구분자, 9줄 패치로 턴당 13.8 → 0.8초). mistral.rs는 1스트림에 느리고 4스트림에 두 배, 호스트 오프로드는 층·토큰당 ik 0.20 ms 대 **442 ms** |
| [09-18](log/2026-09-18.md) | 로컬 모델 번역은 가장 빠른 것이 가장 정확한 것의 네 배로 틀렸다 |
| [09-19](log/2026-09-19.md) | 자체 엔진 bloomery가 첫 토큰을 골랐고(0.0521 tok/s) 밤까지 5.48 tok/s. Rust GPU gemv가 ggml의 **1.86배**. DSpark 검증 비용이 라우팅 expert 바이트 몫과 0.13%p 안에서 일치 — 검증은 공짜가 될 수 없다 |
| [09-20](log/2026-09-20.md) | bloomery CPU 경로의 ik 대비 배수를 18.7배에서 **1.13배**로. 빠진 `#[target_feature]` 하나, 청크 끝마다 잡던 락, 스텝당 14454번의 할당 |
| [09-21](log/2026-09-21.md) | CPU 경로가 깊이 0에서 ik 최속 조합을 여섯 바퀴 전승(85.96 대 84.13)했지만 깊이 4096에서는 ik에 못 미친다. GPU 경로가 첫 토큰을 냈고 3090에서 ik CUDA를 넘었다. 사흘 묵은 HTTP 500 오진 정정 |
| [09-22](log/2026-09-22.md) | 3090에서 창을 맞추니 헤드라인이 깊이 4096에서 0.912배로 뒤집혔고, 깊이 비용은 전부 flash였다. 텐서 코어 flash는 참값 자 검증 뒤 기본값이 됐다. A6000에서는 4096에서 1.115배 |
| [09-23](log/2026-09-23.md) | engram 행은 실제 스트림에서 되풀이된다(48행 중 새 행 코드 8.38·산문 25.72). V4.1 첫 GPU 디코드가 A6000 + 호스트 티어로 25 tok/s. CUDA 13.3에서도 우리 커널은 바이트 그대로 |
| [09-24](log/2026-09-24.md) | bloomery CPU 디코드가 깊이 4096에서 처음 ik를 넘었다(69.4 대 66.9 tok/s). V4.1 GPU 스텝 42 ms의 57 %는 카드가 호스트 expert를 기다린 시간. 공개 Q3_K_M 첫 실측 42.9 tok/s |
| [09-25](log/2026-09-25.md) | 프리필의 날. V4.1은 첫 기준선 30.7 tok/s(ik 165.8)에서 밤까지 pp4096 169.4로. Qwen3 프리필은 342에서 pp4096 7,490 tok/s로 올라 llama.cpp `-ub 4096`의 1.085배 |
| [09-26](log/2026-09-26.md) | V4.1 프롬프트 호출을 union 디스패치·배치 폭 어텐션·카드 expert 타일·층 우선 두 배치로 줄였다(각 +8–25 %). Qwen3 GEMM은 L1TEX가 아니라 지연에 묶여 있었다 |
| [09-27](log/2026-09-27.md) | V4.1을 RTX 3090 한 장에서 36.7 tok/s(예측 33–38). Qwen3-30B 깊이 4096 디코드가 llama.cpp의 1.011배. V4.1 교차 엔진 창은 llama.cpp 행이 차가워 공개 표에서 뺐다 |
| [09-28](log/2026-09-28.md) | 108분 출시 시팅으로 네 모델 공개 표. llama.cpp 대비 디코드 V4.1 1.30–1.38배, Qwen3.6 1.23–1.25배, GLM-5.3 PR 빌드의 1.18–1.25배. Qwen3.8은 0.90배로 진다 |
| [09-29](log/2026-09-29.md) | 채팅 사용 프로필로 V4.1 두 카드 채팅 디코드가 28.8–29.5에서 36.0–45.5 tok/s로. 교체 복사를 엔진 뒤로 미뤄 residency 디코드 +14.4 %. Qwen3.8 카드 expert로 pp 1.81–1.91배 |
| [09-30](log/2026-09-30.md) | 프롬프트 호출이 뜨거운 호스트 expert를 residency 풀로 옮겨 V4.1 디코드 +16…+20 %, Qwen3.8 pp 1.4–1.8배. Qwen3.8 MTP 드래프트와 residency를 합쳐 디코드 +62 % / +33 % |
| [10-01](log/2026-10-01.md) | Qwen3.8의 호스트 전용 다섯 층을 카드로 옮겨 디코드 +5.3 %, pp4096 +19 %. MTP 헤드를 행 목록으로 줄여 패스 −3.5…−6.9 %. GLM-5.3 배치 프리필 |
| [10-06](log/2026-10-06.md) | bloomery 0.2.1. 요청 둘을 한 패스로 돌려 합산 디코드 +25…+37 %(네 모델). GLM-5.3을 두 카드에 실어 디코드 +13 %, 프롬프트 +11 % |
| [10-07](log/2026-10-07.md) | bloomery 0.2.6. Qwen3.8 프롬프트 경로로 pp4096 773 → 1,350 tok/s. 사용자 기본값 세 팔과 소개 영상. Clef-Flash 피카츄 배구는 hint보다 낮다 |
| [10-08](log/2026-10-08.md) | bloomery 0.2.7 후보가 0.2.6보다 Qwen3.8 프롬프트 pp4096 +10.9 %(Q4), pp512 +55.8 %(Q3). MXFP4 한 코어 점곱은 DRAM이 묶는다. Clef-Flash 피카츄 배구 문구만 바꿔 0.118 → 0.462 |
| [10-09](log/2026-10-09.md) | bloomery 0.2.8. Qwen3.8을 두 카드(bp)에 올리면 한 장(a)보다 디코드 +3.5 %, 프롬프트 +38 %. 0.2.8 후보는 0.2.7보다 프롬프트 P 4096 +19 %에 디코드는 그대로 |
| [10-11](log/2026-10-11.md) | Qwen3.8 프롬프트를 두 단위로 나눠 걸어 P 4096 +26 %(예측 +36…+47 %, 빗나간 항은 카드 꼬리). MiMo 카드 전문가로 디코드 20.07 → 25.31 tok/s. NVMe O_DIRECT 읽기는 큐 깊이 16에서 6.77 GB/s |
| [10-12](log/2026-10-12.md) | Qwen3.8 NVMe 티어(20 GiB 아레나)의 refill 경로 수정으로 디코드 39.43 → 42.21 tok/s, +7.1 %(예측 +3…+13 %). 채우기 한 번의 단축은 도출보다 작다 |
| [10-13](log/2026-10-13.md) | Qwen3.8 MTP 드래프트를 강제 id 스트림으로 A/B: 페이지드 16 GiB 플랜에서 폭 선택기 +5.6 %, 고정 4행 +0.9 %, 흐름 모델 두 번 닫힘. churn 풀을 호스트에 안 올리는 규칙은 −37.5 % |
| [10-25](log/2026-10-25.md) | M4 Pro Mac 한 시팅에서 bloomery Metal이 같은 가중치로 mlx-lm보다 프롬프트 +3.7 %·디코드 +8.8 %, llama.cpp보다 +26.6 %·+29 %(`[dev]`) |
| [11-03](log/2026-11-03.md) | DGX Spark(중고) 도착. GPU 읽기 259 GB/s, CPU와 GPU가 한 대역폭을 나눈다. NVMe 순차 읽기 14.89 GB/s로 워크스테이션의 2.1–2.5배. 워크스테이션에 18 TB HDD |
| [11-04](log/2026-11-04.md) | Spark 엔진 비교의 밤: Qwen3.6·3.8 MTP가 bloomery를 늦추는 자리를 nsys로 나눴다. 워크스테이션–Spark 10GbE 직결의 64 B 왕복은 busy-poll로 512 → 26.5 µs |
| [11-05](log/2026-11-05.md) | Spark를 V4.1 전문가 티어 노드로 붙였다. 같은 128 GB 호스트 룸에서 ws 단독 decode 19·pp 29가 Spark를 붙이면 35·106, 가장 차가운 전문가를 Spark에 주면 49·211 |
| [11-24](log/2026-11-24.md) | 워크스테이션–Spark를 ConnectX 100GbE로 직결, 양방향 98–99 Gb/s, RDMA 64 B 왕복 1.25 µs. 케이블을 늦게 꽂은 CX-7은 송신 14 Gb/s였고 펌웨어 점검 도구의 커널 oops를 냈다. 재부팅이 둘 다 풀었다 |
| [12-18](log/2026-12-18.md) | 워크스테이션 HDD를 18 TB 넷으로 늘려 RAID0 `/data`와 RAID5 `/vault`로 나눴다. RAID0 파일 읽기 771 MB/s. ASMedia SATA 컨트롤러가 NCQ 쓰기에서 멈춰 NCQ를 껐다. RAM에 드는 모델은 `/data`로 옮겼다 |

09-22까지는 실험당 한 파일이었고, 날짜 파일로 합치며 줄였다. 옛 파일명과 새 위치의 대응은 [`log/moved.tsv`](log/moved.tsv)에 있고, 옛 원문은 커밋 `c27c3a7`(09-11–09-21)과 `d62f650`(09-22)에 그대로 남아 있다. 새 기록의 형식은 커밋 훅 [`tools/check-log.py`](tools/check-log.py)가 잰다.

## 다음

~~다음 과제는 이 기계에서 뮤직비디오를 만드는 것이고, 그 비용에 대한 질문이 큐의 대부분이다.~~ 2026-11-03 선 그음: Spark가 들어왔다. 다음 과제는 Spark 한 대에서 bloomery와 경쟁 엔진(Flare, Atlas, Strata, vLLM, SGLang, llama.cpp, sparkinfer)을 같은 모델로 재는 것이다. 엔진마다 기본 설정과 커뮤니티 최고 레시피 두 줄을 잰다. 모델은 Qwen3.8-Flash-Next(FP4-Local, NVFP4, GGUF)와 Qwen3.6-35B-A3B다. 목록은 [`docs/v41-experiment-plan.md`](docs/v41-experiment-plan.md)와 트래커(WKS)에 있다.

## Layout

```
log/        하루 한 파일, 실험은 절. 측정한 기록
configs/    기계에서 실제로 돌아가는 스크립트, 그대로 복사
tools/      기록 수단: 러너, 게이트, VHS 테이프
docs/       긴 글: 업스트림 버그 서류, 방법, 하드웨어 노트
assets/     클립과 시트
CLAUDE.md   이 리포에서 일하는 에이전트용 컨텍스트
```

자주 쓰는 것: 서빙 [`configs/v41-serve.sh`](configs/v41-serve.sh), 모델 내려받기 [`tools/fetch-gguf.sh`](tools/fetch-gguf.sh), 전력 스위프 [`tools/ik/gpu-power-sweep.sh`](tools/ik/gpu-power-sweep.sh), 서빙 배치 시트 [`assets/placement-sheet.html`](assets/placement-sheet.html). 긴 글은 [처리량 모형](docs/throughput-model.md) · [V4.1 서빙](docs/v41-serving.md) · [조용한 기계](docs/quiet-machine.md) · [보드 펌웨어](docs/wrx80e-bios-setup.md) · [도구 인계](docs/tool-handoff.md) · [프롬프트 작성](docs/prompt-writing.md).

## 이 로그가 낳은 프로젝트

측정하다 도구가 없어서 만든 것이 셋 있다. 셋 다 MIT이고 포크가 아니다.

- **[bloomery](https://github.com/midagedev/bloomery)**: GPU보다 큰 MoE 모델용 추론 서버, Rust로 HTTP부터 CUDA 커널까지. `llama-server`를 대신해 꽂는다. NVIDIA 카드, DGX Spark, Apple Silicon(Metal)에서 돈다. 09-19에 첫 토큰을 골랐다([기록](log/2026-09-19.md)).

- **[toktape](https://github.com/midagedev/toktape)**: 로컬 LLM 서빙용 블랙박스 테이프. 돌고 있는 `llama-server`에 붙어 한 실행을 `.tape`에 담고, 모델 위치와 실제 속도를 카드에 찍는다. 이 README의 클립이 이것으로 녹화됐다. 증인 없는 tok/s는 일주일 뒤 저자 본인도 검증하지 못한다.
- **[exl3-serve](https://github.com/midagedev/exl3-serve)**: [ExLlamaV3](https://github.com/turboderp-org/exllamav3)용 `llama-server` 호환 HTTP 앞단. ExLlamaV3에는 서버가 없어서 `llama-server`용 도구가 EXL3 모델을 못 돌렸다([맞추는 데 든 값](log/2026-09-15.md#exl3-serve-and-tabbyapi-timings)).
