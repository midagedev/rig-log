#!/usr/bin/env python3
"""ws+Spark cost model: decode and prefill of V4.1-Flash Q3_K_M on the box (A6000 stage) with the DGX Spark as a
TCP tier node, from measured constants, so a configuration is priced before a sitting (AGENTS.md "derive first").

Every constant names its source; [derived] marks a number that is a derivation, not a measurement. Run it with no
arguments for the table; `--check` prints the two 2026-11-05 sittings beside the model.
"""
import math
import sys

# ---- measured constants (box = A6000 stage + EPYC host; Spark = GB10 over the direct 10GbE) ----
CARD_FRONT_MS = 17.0        # plan a decode step, kernels on the A6000 (nsys 2026-09-24)
STEP_A_MS = 19.4            # plan a warm step, residency mid, prose 512 n 96 (sittings 2026-11-05 06:55, 07:40, last10 p50)
STEP_A_P50_MS = 21.7        # plan a step p50 over the 96 tokens (the headline 46.0 tok/s(p50)); the gap model uses the warm step
HOST_WAIT_A_MS = STEP_A_MS - CARD_FRONT_MS   # exposed host wait at plan a [derived]
HOST_SLOT_MS = 0.14         # host leg per host slot (sparktier: 135-145 us a slot at 119 GB/s)
LAYERS = 40
A_RTT_FLOOR_US = 52         # 8 KiB TCP round trip on the direct link (sparktier 4.2)
A_ENGINE_US = (175, 240)    # node round trip a per layer as the lock sitting read it [derived, two readings]
LINK_GBPS = 1.24            # one-way TCP throughput on the 10GbE link (docs/contrib/dgx-spark, spark-wire-tuning)
GB10_GBPS = 209             # GB10 measured read bandwidth (sparktier: 208.8 GB/s)
NVME_GBPS_QD4 = 5.7         # box drive at QD 4 (qdsweep); 2.5 at QD 1
NODE_TIER_GB = 94.65        # the Spark tier at BLOOMERY_CARD_BUDGET=90G (5,643 of 7,499 experts)
NODE_SHARE = 5643 / 12692   # the node's share of the experts the host served at plan a [derived from the census]
# prefill, plan a, P 512 (card A sitting): card_in 36.1 ms a layer, host union 28.8 ms a layer; pp 220 = 2.33 s
PF_CARD_MS = 36.1
PF_HOST_MS = 28.8
PP_A = 220.0
P = 512
HIDDEN = 7168
N_USED = 6


def decode_split(a_us):
    """Experts split per layer (today): the node answers every layer, a round trip a each."""
    return STEP_A_MS + LAYERS * a_us / 1000.0


def decode_layer_pipeline(spark_layers, per_layer_ms):
    """The Spark holds whole layers: one round trip a step, the box runs the rest. per_layer_ms is the GB10's time
    for one layer of one token [derived: ~150 MB routed+dense bytes at 209 GB/s = 0.72 ms + launches ~0.2 ms]."""
    box = STEP_A_MS * (LAYERS - spark_layers) / LAYERS
    return box + spark_layers * per_layer_ms + 2 * A_RTT_FLOOR_US / 1000.0 + 0.2


def decode_streams(k, a_us, with_node):
    """k streams decoded together (bloomery-serve --parallel k): one step serves k rows. The host leg grows with the
    union of the k rows' routed experts [derived: union factor 1 + 0.75 (k-1) up to the pool]; the card front grows
    little (attention k rows, the card's experts' union). With the node, the node takes its share of the host union
    in ONE trip for all k rows (page MAX_ROWS = 4), so a is paid once a layer, not once a row. Host slots at plan a,
    one row: 83 a token (sparktier); host leg = slots x HOST_SLOT_MS, exposed only above the card front."""
    union = 1.0 + 0.75 * (k - 1)
    card = CARD_FRONT_MS * (1.0 + 0.06 * (k - 1))
    host_slots = 83 * union * ((1 - NODE_SHARE) if with_node else 1.0)
    host = host_slots * HOST_SLOT_MS
    node = (LAYERS * a_us / 1000.0) if with_node else 0.0
    step = max(card, host) + node + HOST_WAIT_A_MS   # the exposed wait plan a pays at k=1 (calibrates k=1 to 19.4)
    return step, k * 1000.0 / step


NVME_MS_PER_GB_SHORT = 6.0 / 27.4   # ms of warm step per GB of routed experts past RAM; three points on one line: sparkroom 0.22,
                                    # smallroom 2026-11-05 room 160G 0.20 (62 GB) and 128G 0.26 (94 GB) (sparkroom sitting 2026-11-05: 27.4 GB on
                                     # NVMe (paged 124 - arena 96.6) cost 25.5 - 19.4 = 6.1 ms a step) [derived from one point]


def decode_bigger_quant(bpw, ram_gb=328.0, hot_hit=None, resident_gb=None):
    """A quant that does not fit the box (RAM 256 + A6000 48 + 3090 24 = 328 GB): ws alone pages the missing experts
    from NVMe each token; ws+Spark holds them on the node. Q3_K_M = 324 GB at ~3.44 bpw; bytes a token = 6 routed x 40
    layers x 19.3 MB x bpw/3.44 [derived]. The NVMe term is NVME_MS_PER_GB_SHORT x the GB past RAM (the sparkroom
    point, residency's hot share folded in); hot_hit given overrides it with the older guess."""
    # resident bytes exclude the Engram table (sparse rows read from the file): Q3_K_M 324 GB holds 79 GB of it, so
    # 245 GB are resident; a file's own resident_gb overrides the bpw scaling (inventory the split, not the file size)
    file_gb = resident_gb if resident_gb is not None else 245.0 * bpw / 3.44
    missing = max(0.0, file_gb - ram_gb + 20.0)   # 20 GB of KV, scratch and the page cache's floor [derived]
    tok_gb = 6 * LAYERS * 0.0193 * bpw / 3.44
    if hot_hit is None:
        nvme_ms = NVME_MS_PER_GB_SHORT * missing * bpw / 3.44
    else:
        nvme_ms = tok_gb * (missing / file_gb) * (1 - hot_hit) / NVME_GBPS_QD4 * 1000.0
    ws_alone = STEP_A_MS * bpw / 3.44 + nvme_ms
    ws_spark = decode_split(175) * bpw / 3.44
    return file_gb, missing, ws_alone, ws_spark


def decode_other_model(total_b, active_b, bpw, ram_gb=328.0):
    """Another MoE at a quant the box cannot hold: bytes a token = active params x bpw / 8, read by the box's card share
    (768 GB/s), its host (119 GB/s) and the node (209 GB/s) beside each other [derived: bandwidth-bound, the 40 round
    trips added]; ws alone pages the missing share from NVMe at the sparkroom point's ms per GB short, scaled by the
    model's bytes a token against V4.1-Flash Q3_K_M's."""
    file_gb = total_b * bpw / 8
    missing = max(0.0, file_gb - ram_gb + 20.0)
    tok_gb = active_b * bpw / 8
    card_share = min(1.0, 48.0 / file_gb)
    raw = tok_gb * (card_share / 768.0 + (1 - card_share) / 119.0) * 1000.0
    # calibrated: V4.1-Flash Q3_K_M (753 B, 22 B active, 3.44 bpw) reads 19.4 ms warm on the box (CAL)
    cal_raw = (22 * 3.44 / 8) * (min(1.0, 48.0 / (753 * 3.44 / 8)) / 768.0 + (1 - min(1.0, 48.0 / (753 * 3.44 / 8))) / 119.0) * 1000.0
    box_ms = raw * STEP_A_MS / cal_raw
    nvme_ms = NVME_MS_PER_GB_SHORT * missing * tok_gb / (22 * 3.44 / 8)
    node_share = min(missing, NODE_TIER_GB) / file_gb
    spark_ms = box_ms * (1 - node_share) + tok_gb * node_share / 209.0 * 1000.0 + LAYERS * 0.2
    return file_gb, missing, box_ms + nvme_ms, spark_ms


PF_PASS_MS = 29.0           # per layer per pass of 512 with the group pipeline on (P 4096: 416-427 pp = 8 passes x ~29 ms + a leg)


def prefill_passes(p, cut=512):
    """Plan a, a prompt of p positions cut at `cut` positions a pass (T_MAX = 512 today): per layer the passes' card
    terms in a row plus one exposed host leg (the pipeline's fill and drain) [derived]. One pass (P 512 today) has no
    overlap at all: card 36.1 + host 28.8 serial = 58 ms -> 220 measured."""
    passes = -(-p // cut)
    if passes == 1:
        per_layer = PF_CARD_MS + PF_HOST_MS
    else:
        per_layer = passes * PF_PASS_MS * cut / 512.0 + PF_HOST_MS * cut / 512.0
    return p / (LAYERS * per_layer / 1000.0), passes


def prefill_host_reads_node(cache_warm):
    """nodebatch today: the host serves the node's experts in the batch, read from the file each prompt."""
    per_layer_file_ms = NODE_TIER_GB / LAYERS / NVME_GBPS_QD4 * 1000.0 * (1.0 - cache_warm)
    per_layer = max(PF_CARD_MS, PF_HOST_MS * (1 - NODE_SHARE) + per_layer_file_ms)
    return P / (LAYERS * per_layer / 1000.0)


def prefill_node_computes(return_bytes_per_elem):
    """The node runs the block for its experts: send Q8 act, compute on the GB10, return its rows (Packed)."""
    send_mb = P * (HIDDEN + HIDDEN // 32 * 4) / 1e6
    ret_mb = NODE_SHARE * P * N_USED * HIDDEN * return_bytes_per_elem / 1e6
    link_ms = (send_mb + ret_mb) / LINK_GBPS / 1e3 * 1e3
    node_read_ms = NODE_TIER_GB / LAYERS / GB10_GBPS * 1000.0
    node_flops_ms = 5.0  # [derived] 2.7e11 flop a layer at ~50 TFLOPS realised
    node_leg = link_ms + node_read_ms + node_flops_ms
    per_layer = max(PF_CARD_MS, PF_HOST_MS * (1 - NODE_SHARE), node_leg)
    return P / (LAYERS * per_layer / 1000.0), node_leg



# ---------------------------------------------------------------------------------------------------------------
# 2026-11-24: ws is one RTX 5090 (32 GB) + the 32-core EPYC host (252 GiB), the Spark joined by the direct ConnectX
# 100GbE link, RDMA. The 10GbE / A6000 constants and functions above stay as the history the 11-05 sittings read.
# Every constant names its source; [derived] marks a derivation, [assumed] a number no measurement fixes yet.
# ---------------------------------------------------------------------------------------------------------------
RDMA_GBPS = 12.25            # ib_write_bw 1 MiB, 4 QPs: 98.0 Gb/s both ways (rig-log log/2026-11-24.md#spark-cx7-hotplug, after the Spark's reboot)
RDMA_ONEWAY_US = ((64, 1.25), (8192, 3.18), (16384, 4.10))   # ib_write_lat t_typical, ws<->Spark, one way (perftest prints half the ping-pong; the
                                                             # log's table headlines it a round trip, but 8 KiB cannot be a round trip at 12.25 GB/s)
RDMA_SLOPE_US_KIB = (4.10 - 3.18) / 8.0   # 0.115 us a KiB between 8 and 16 KiB, one write in flight [derived from the two rows]
RDMA_FLOOR_RTT_US = 2.5      # 2 x 1.25 us, 64 B: the verbs floor
TCP_CX_GBPS = {"ws->Spark": (27.4, 99.0), "Spark->ws": (43.9, 99.0)}   # iperf3 1 stream, 4 streams (same log): one TCP stream is far under the line
TCP_CX_RTT_US = ((64, 12.4), (8192, 18.5), (16384, 20.0))   # wire-pingpong.py MTU 9000, p50, an upper bound (python at both ends), measured after the Spark rebooted at 23:13 (lead, from rig-log 266c06b, log 2026-11-24#cx-link): 64 B 12.4, 8 KiB 18.5 [measured]; 16 KiB 20.0 [derived: +8 KiB of wire at 98 Gb/s]. The first-pass 12.6/22.5/32.3 and the 14 Gb/s Spark->ws reading were the hot-added CX-7 state, not reproduced (ib_write_bw -R Spark->ws 98.05 Gb/s 1 MiB 1 QP, 98.03 64 KiB, 98.04 4 QP)
STEP_5090_MS = 1000.0 / 30.24          # ws alone, V4.1 bq3km + r8, unset ctx, depth 512, 0.3.15 sitting (README 5090 table; release notes read 30.28)
PP_5090 = {512: 245.87, 4096: 402.19}   # same rows
CARD_EXPERTS_5090, HOST_EXPERTS_5090 = 1581, 13779   # plan a at ctx 16384, the 11-17 look's plan line (26.6 GB card, 212.3 GB host leg), paged 19.8 GB
NODE_EXPERTS_90G = 5596      # the Spark tier at BLOOMERY_CARD_BUDGET=90G, 93.9 GB (the 11-17 plan line; 5,643 / 94.65 GB on the A6000 plan)
HIDDEN_V41 = 5120            # r3node report (V4.1 row = 20,480 B); the 7168 above is the older figure and is unused here
ROW_B = HIDDEN_V41 * 4
GO_B = 5540                  # Q8 image 5,440 B + selection, as r3node counted; the go carries it and the count word
EXPERT_MB = 16.77            # Q3_K_M gate+up+down per expert
GB10_SLOT_US = EXPERT_MB / GB10_GBPS * 1000.0     # 80.2 us a node slot [derived: 16.77 MB / 208.8 GB/s]
HOST_SLOT_US = 142.0         # host slot, 16.77 MB at 118 GB/s (sparktier 4.1)
CARD_SHADOW_US = 100.0       # card experts' window a layer on the 5090 [assumed: wc 150.7 us measured on the A6000 plan, sparkr0]
HOPS_US = 11.0               # pump pick-up at both ends (spin, ~1 us each) + the GPU's poll of a host word at both ends (3-5 us each) [assumed]
CHAIN_US = (25.0, 40.0, 60.0)    # node-side kernel chain floor a layer, launches/small kernels between the go and the done [assumed 25..60, sparktier 4.2]
                                 # THE ONE TERM THE MODEL CANNOT CLOSE with the engine round trip: the sitting reads it
POOL_TAX = 32.0 / 31.0       # BLOOMERY_THREADS=31 stretches the host leg by one participant's share [derived]


def oneway_us(nbytes, table=RDMA_ONEWAY_US, slope=RDMA_SLOPE_US_KIB):
    """One RDMA write of nbytes, one way: the measured points, linear between them, the 8..16 KiB slope past 16 KiB."""
    pts = list(table)
    if nbytes <= pts[0][0]:
        return pts[0][1]
    for (b0, t0), (b1, t1) in zip(pts, pts[1:]):
        if nbytes <= b1:
            return t0 + (t1 - t0) * (nbytes - b0) / (b1 - b0)
    return pts[-1][1] + slope * (nbytes - pts[-1][0]) / 1024.0


def tcp_oneway_us(nbytes, direction="Spark->ws"):
    """One TCP message on the ConnectX link: half the python ping-pong (an upper bound), plus the stream rate past 16 KiB."""
    pts = [(b, t / 2.0) for b, t in TCP_CX_RTT_US]
    if nbytes <= pts[0][0]:
        return pts[0][1]
    for (b0, t0), (b1, t1) in zip(pts, pts[1:]):
        if nbytes <= b1:
            return t0 + (t1 - t0) * (nbytes - b0) / (b1 - b0)
    gbps = TCP_CX_GBPS[direction][0]
    return pts[-1][1] + (nbytes - pts[-1][0]) * 8.0 / (gbps * 1e3)


def tier_leg_us(k, chain_us=CHAIN_US[1], link="rdma"):
    """One layer's node leg with k node slots (k >= 1): go across, hops, the chain floor, k slots on the GB10, the done across.
    A layer with no node pick is skipped (8409b68f0) and costs the node nothing."""
    if k <= 0:
        return 0.0
    done_b = 12 + ROW_B * k      # compact done: k rows after the count (r3node: 12 B, 20,492 B, 40,972 B)
    if link == "rdma":
        wire = oneway_us(GO_B) + oneway_us(done_b)
        hops = HOPS_US
    else:
        wire = tcp_oneway_us(GO_B, "ws->Spark") + tcp_oneway_us(done_b, "Spark->ws")
        hops = HOPS_US + 20.0    # the TCP receiver threads' wakeups at both ends [assumed]
    return wire + hops + chain_us + GB10_SLOT_US * k


def _poisson(m, top=30):
    p, out = math.exp(-m), []
    for i in range(top):
        out.append(p)
        p *= m / (i + 1)
    return out


def layer_wall_us(m, f, front_us, chain_us=CHAIN_US[1], overlap=True, link="rdma", tax=1.0, with_node=True):
    """E[wall of a layer], us: the front plus max(card shadow, host leg, node leg). n host-served slots ~ Poisson(m);
    the node takes each with probability f, so by thinning the node's k ~ Poisson(m f) and the host's h ~ Poisson(m (1 - f)), independent."""
    f = f if with_node else 0.0
    ph, pk = _poisson(m * (1.0 - f)), _poisson(m * f)
    e = 0.0
    for h, wh in enumerate(ph):
        for k, wk in enumerate(pk):
            host = HOST_SLOT_US * h * tax
            tier = tier_leg_us(k, chain_us, link)
            leg = max(CARD_SHADOW_US, host, tier) if overlap else max(CARD_SHADOW_US, host) + tier
            e += wh * wk * leg
    return front_us + e


def calibrate_m(front_ms, nvme_ms=0.0, target_ms=STEP_5090_MS):
    """The host slots a layer (m) that make ws alone read the measured step with the given card front (ms a step) and NVMe share (ms a step)."""
    lo, hi = 0.01, 12.0
    for _ in range(60):
        mid = (lo + hi) / 2.0
        step = LAYERS * layer_wall_us(mid, 0.0, front_ms * 1000.0 / LAYERS, with_node=False) / 1000.0 + nvme_ms
        lo, hi = (mid, hi) if step < target_ms else (lo, mid)
    return (lo + hi) / 2.0


def decode_5090(front_ms, f, nvme_ms=0.0, chain_us=CHAIN_US[1], overlap=True, link="rdma", tax=1.0):
    """(step ms, tok/s, host slots a token off the node, node slots a token, node leg ms a step) of ws + Spark; the m is calibrated on ws alone."""
    m = calibrate_m(front_ms, nvme_ms)
    step = LAYERS * layer_wall_us(m, f, front_ms * 1000.0 / LAYERS, chain_us, overlap, link, tax) / 1000.0
    legs = LAYERS * sum(w * tier_leg_us(k, chain_us, link) for k, w in enumerate(_poisson(m * f))) / 1000.0
    return step, 1000.0 / step, LAYERS * m * (1.0 - f), LAYERS * m * f, legs


def rdma_main():
    print("== 2026-11-24: ws (RTX 5090) + Spark over ConnectX RDMA, V4.1 Q3_K_M, decode depth 512 [derived unless marked] ==")
    print("link: %.2f GB/s a way [measured], 64 B %.2f / 8 KiB %.2f / 16 KiB %.2f us one way [measured]; the 10GbE era: %.2f GB/s, 52 us RTT floor" %
          (RDMA_GBPS, *(t for _, t in RDMA_ONEWAY_US), LINK_GBPS))
    print("messages: go %d B one way %.2f us; done k=1 %.2f us, k=2 %.2f us, k=4 %.2f us (compact reply, r3node)" %
          (GO_B, oneway_us(GO_B), oneway_us(12 + ROW_B), oneway_us(12 + 2 * ROW_B), oneway_us(12 + 4 * ROW_B)))
    print("ws alone [measured]: %.2f ms a step = 30.24 tok/s; pp %.2f / %.2f at P 512 / 4096 (0.3.15 sitting, bq3km, unset ctx)" % (STEP_5090_MS, PP_5090[512], PP_5090[4096]))
    f_id = NODE_EXPERTS_90G / (CARD_EXPERTS_5090 and (HOST_EXPERTS_5090 - 0))   # id-order block: the node's byte share of the off-card experts
    print("node share of host-served slots: id-order block f = %d / %d = %.3f [derived]; hot-first f ~ 0.6 [measured #1162: 0.58..0.73 at 100 GB]" % (NODE_EXPERTS_90G, HOST_EXPERTS_5090, f_id))
    print("per-layer round trip, one slot, chain floor %d us: RDMA %.0f us, TCP on the same wire %.0f us [derived; the chain floor is the unclosed term]" %
          (CHAIN_US[1], tier_leg_us(1, link="rdma"), tier_leg_us(1, link="tcp")))
    print("  of which the wire is %.1f us (RDMA) against %.1f us (TCP): the link term is %.0f%% of the leg; GB10 slot %.0f us, chain %d us" %
          (oneway_us(GO_B) + oneway_us(12 + ROW_B), tcp_oneway_us(GO_B, "ws->Spark") + tcp_oneway_us(12 + ROW_B), 100 * (oneway_us(GO_B) + oneway_us(12 + ROW_B)) / tier_leg_us(1),
           GB10_SLOT_US, CHAIN_US[1]))
    print("decode step, ws alone calibrated to %.2f ms; card front F (serial, ms a step) is the free split, host slots a token follow from it [derived]" % STEP_5090_MS)
    print("  F ms | host slots/token | NVMe ms | f    | link | overlap | step ms | tok/s | vs alone | host slots | node slots | node leg ms")
    for nvme in (0.0, 4.0):
        for F in (10.5, 14.5, 18.5):
            m = calibrate_m(F, nvme)
            for f in (f_id, 0.6):
                for link, overlap in (("rdma", True), ("rdma", False), ("tcp", True)):
                    st, tps, hs, ns, legs = decode_5090(F, f, nvme, overlap=overlap, link=link)
                    print("  %4.1f | %5.0f | %4.1f | %.3f | %-4s | %-7s | %6.2f | %5.1f | %+5.0f%% | %5.0f | %5.0f | %5.2f" %
                          (F, m * LAYERS, nvme, f, link, "hidden" if overlap else "serial", st, tps, (STEP_5090_MS / st - 1) * 100, hs, ns, legs))
    print("THREADS=31 (host leg x %.3f), F 14.5, f %.3f, NVMe 0, RDMA hidden / serial:" % (POOL_TAX, f_id))
    for overlap in (True, False):
        st, tps, *_ = decode_5090(14.5, f_id, 0.0, overlap=overlap, tax=POOL_TAX)
        print("  %-6s %.2f ms %.1f tok/s (%+.0f%% against ws alone)" % ("hidden" if overlap else "serial", st, tps, (STEP_5090_MS / st - 1) * 100))
    print("chain floor sensitivity (F 14.5, f %.3f, RDMA serial, the case where the node leg shows): " % f_id +
          ", ".join("%d us -> %.1f tok/s" % (c, decode_5090(14.5, f_id, 0.0, c, False)[1]) for c in CHAIN_US))
    st14, _, hs14, ns14, _ = decode_5090(14.5, f_id)
    print("resource timeline a step, F 14.5, f %.3f, hidden (step %.1f ms): card %.1f ms (front, serial) + its shadow under the host leg | host DRAM %.1f ms (%.0f slots) | NVMe 0 | PCIe ~3.6 ms (residency, 11-17) | link %.2f ms (%.1f MB a step) | Spark GB10 %.1f ms (%.0f slots), idle %.0f%%" %
          (f_id, st14, 14.5, hs14 * HOST_SLOT_US / 1000.0, hs14, LAYERS * (GO_B + 12 + ROW_B * ns14 / LAYERS) / (RDMA_GBPS * 1e9) * 1e3, LAYERS * (GO_B + 12 + ROW_B * ns14 / LAYERS) / 1e6,
           ns14 * GB10_SLOT_US / 1000.0, ns14, 100 - 100 * ns14 * GB10_SLOT_US / 1000.0 / st14))
    print("balance: the host leg and the node leg meet at f = %.2f (F 14.5, hidden): past it a larger node share is the node's wall" % _balance_f(14.5))
    print("prefill, per layer-pass (P 512 is one pass; P 4096 is eight pipelined) [derived]")
    for P, ws_ms in ((512, 1000.0 * 512 / PP_5090[512] / LAYERS), (4096, 1000.0 * 4096 / PP_5090[4096] / LAYERS / 8)):
        print("  ws alone P %d: %.1f ms a layer-pass" % (P, ws_ms))
    card, union = 21.0, 31.0   # c + u = 52.1 ms at P 512 (one pass, serial), u ~ the P 4096 pass 31.8 ms (the host union binds the pipeline) [derived]
    u_node = union * (HOST_EXPERTS_5090 - NODE_EXPERTS_90G) / HOST_EXPERTS_5090
    req_mb = 512 * (HIDDEN_V41 + HIDDEN_V41 // 32 * 4 + 24) / 1e6
    node_slots = 512 * 6 * 0.55 * f_id
    rep_mb = node_slots * ROW_B / 1e6
    req_ms = req_mb / (TCP_CX_GBPS["ws->Spark"][0] / 8 * 1e3) * 1e3
    rep_ms = rep_mb / (TCP_CX_GBPS["Spark->ws"][0] / 8 * 1e3) * 1e3
    node_leg = req_ms + 16.0 + 3.5 + rep_ms + rep_mb / 11e3 * 1e3 / 1e3 + 1.0
    print("  the block rides the TCP control channel (node/block.rs), not the RDMA link: request %.1f MB at %.1f Gb/s = %.2f ms, reply %.1f MB (%d node slots) at %.1f Gb/s = %.2f ms" %
          (req_mb, TCP_CX_GBPS["ws->Spark"][0], req_ms, rep_mb, node_slots, TCP_CX_GBPS["Spark->ws"][0], rep_ms))
    print("  card %.0f ms, host union %.0f -> %.1f ms (the node's share of host experts leaves it), node leg %.1f ms (GB10 16 + pack 3.5 + wire + landing + 1)" % (card, union, u_node, node_leg))
    print("  the 11-05 sitting (A6000, 10GbE TCP, nodeprefill) read 114..127 against ws alone 219 = 0.55; its serial model (node leg 57.7 + card 29.4 ms) gave 147, so measured / serial = 0.82 [measured, derived]")
    for P, passes in ((512, 1), (4096, 8)):
        ser = card + u_node + node_leg if passes == 1 else max(card, u_node + node_leg)
        ovl = card + max(u_node, node_leg) if passes == 1 else max(card, u_node, node_leg)
        base = 1000.0 * 512 / PP_5090[512] / LAYERS if passes == 1 else 1000.0 * 4096 / PP_5090[4096] / LAYERS / 8
        likely = P / (LAYERS * passes * ser / 1000.0) * 0.82
        print("  P %4d: host thread waits the reply in line %.1f ms -> %.0f pp (%+.0f%%), x 0.82 as 11-05 read -> %.0f (%+.0f%%) | node leg overlapped with the union %.1f ms -> %.0f pp (%+.0f%%) | ws alone %.0f" %
              (P, ser, P / (LAYERS * passes * ser / 1000.0), (base / ser - 1) * 100, likely, (likely / PP_5090[P] - 1) * 100, ovl, P / (LAYERS * passes * ovl / 1000.0), (base / ovl - 1) * 100, PP_5090[P]))
    print("k streams: V4.1's node tier is opened for one column (deepseek41 body.rs node_hparams: open.cols != 1 is refused, the page holds PAIR_ROWS = 2 rows for the")
    print("  verify pair only), so --parallel k does not reach a node tier on main; the k-stream rows of the old model stay history.")
    look2_main()

# --- the 2026-11-17 look2 anchor (same machine, Q3_K_M, ctx 16384, 5090 + Spark over the 10GbE TCP link, commit 4b258a7f) ---
# specs/day1117/spark5090-r2.log: the first request of a fresh server is cold (tens of thousands of major faults), later requests of
# the same server warm. Step ms = 1000 / tg. [measured] unless marked.
LOOK2_A_WARM_MS = (17.5, 16.5, 16.3, 15.9)       # ws alone, plan a, D 512, requests 5..8 of one server (majflt 114..1071)
LOOK2_A_COLD_MS = 34.5                           # ws alone, the first request (539 ids, majflt 66,986, 24 MB/step read in decode)
LOOK2_B10_WARM_MS = (23.8, 23.8, 24.3, 23.5)     # + Spark, BLOOMERY_TIER_LINK=tcp on 10GbE, D 512, same requests
LOOK2_B10_COLD_MS = 30.4                         # + Spark, first request (majflt 61,878)
LOOK2_A4096_MS = (31.6, 24.9)                    # D 4096 requests; the first still pages (744 MB read in decode), the second less (981 MB, tg 40.1)
LOOK2_B10_4096_MS = (26.1, 24.3)
LOOK2_PP_A = {512: (299.7, 302.8, 317.0, 316.2), 4096: (344.7, 396.8)}
LOOK2_PP_B10 = {512: (148.2, 130.3, 148.5, 147.9), 4096: (226.7, 226.6)}
TRIPS = (27.0, 35.0)                             # layers with a node pick a step (nodeskip; the old model's 27.6, widened) [derived]
FRAME_SAVE_US = (0.0, 20.0)                      # the per-layer Enqueue frame is TCP on both links: 52 us RTT floor on 10GbE, 12.6 us on the CX [derived]


def look2_main():
    mean = lambda t: sum(t) / len(t)
    a, b = mean(LOOK2_A_WARM_MS), mean(LOOK2_B10_WARM_MS)
    print("== recalibration to the 2026-11-17 look2 [measured; step = 1000 / tg] ==")
    print("  D 512 warm: ws alone %.1f ms (%.1f tok/s), + Spark on 10GbE TCP %.1f ms (%.1f tok/s): the Spark LOSES %.0f%% when A's pages are warm" %
          (a, 1000 / a, b, 1000 / b, (1 - a / b) * 100))
    print("  D 512 first request (cold): ws alone %.1f ms (%.1f tok/s), + Spark %.1f ms (%.1f tok/s): +%.0f%%; the README's 30.24 is this regime" %
          (LOOK2_A_COLD_MS, 1000 / LOOK2_A_COLD_MS, LOOK2_B10_COLD_MS, 1000 / LOOK2_B10_COLD_MS, (LOOK2_A_COLD_MS / LOOK2_B10_COLD_MS - 1) * 100))
    print("  D 4096: ws alone %.1f / %.1f ms (still paging), + Spark %.1f / %.1f ms" % (*LOOK2_A4096_MS, *LOOK2_B10_4096_MS))
    print("  the model above is calibrated to the cold regime (33.07 ms, NVMe in it); A warm is card front + ~2 ms exposed host, so the node can add only its exposed leg:")
    ex = b - a
    print("  B - A warm = %.1f ms exposed over %.0f..%.0f trips = %.0f..%.0f us a trip; the 10GbE leg (go %.0f + done %.0f us wire + hops %.0f + chain %.0f + GB10 slot %.0f) = ~%.0f us: the node leg is SERIAL, not under the card's shadow" %
          (ex, TRIPS[0], TRIPS[1], ex / TRIPS[1] * 1e3, ex / TRIPS[0] * 1e3, 26 + GO_B / 1.24e3,
           26 + (12 + ROW_B) / 1.24e3, HOPS_US, CHAIN_US[1], GB10_SLOT_US, 26 + GO_B / 1.24e3 + 26 + (12 + ROW_B) / 1.24e3 + HOPS_US + CHAIN_US[1] + GB10_SLOT_US * 1.2))
    wire10 = (26 + GO_B / 1.24e3) + (26 + (12 + ROW_B) / 1.24e3)
    wire_rdma = oneway_us(GO_B) + oneway_us(12 + ROW_B)
    lo = (wire10 - wire_rdma) + FRAME_SAVE_US[0]
    hi = (wire10 - wire_rdma) + FRAME_SAVE_US[1]
    s_lo, s_hi = TRIPS[0] * lo / 1e3, TRIPS[1] * hi / 1e3
    print("  RDMA saves %.0f..%.0f us a trip (wire %.0f -> %.1f us, + the frame on the CX) x %.0f..%.0f trips = %.1f..%.1f ms a step" % (lo, hi, wire10, wire_rdma, TRIPS[0], TRIPS[1], s_lo, s_hi))
    r_lo, r_hi = b - s_hi, b - s_lo
    print("  predicted, + Spark over RDMA, D 512 warm: %.1f..%.1f ms = %.1f..%.1f tok/s (centre %.1f); ws alone warm %.1f tok/s: Spark %+.0f..%+.0f%% [derived; the open term is the engine round trip over RDMA]" %
          (r_lo, r_hi, 1000 / r_hi, 1000 / r_lo, 1000 / ((r_lo + r_hi) / 2), 1000 / a, (a / r_hi - 1) * 100, (a / r_lo - 1) * 100))
    print("  cold first request: %.1f ms - %.1f..%.1f = %.1f..%.1f ms = %.1f..%.1f tok/s against ws alone %.1f: Spark %+.0f..%+.0f%% [derived]" %
          (LOOK2_B10_COLD_MS, s_hi, s_lo, LOOK2_B10_COLD_MS - s_hi, LOOK2_B10_COLD_MS - s_lo, 1000 / (LOOK2_B10_COLD_MS - s_lo), 1000 / (LOOK2_B10_COLD_MS - s_hi), 1000 / LOOK2_A_COLD_MS,
           (LOOK2_A_COLD_MS / (LOOK2_B10_COLD_MS - s_lo) - 1) * 100, (LOOK2_A_COLD_MS / (LOOK2_B10_COLD_MS - s_hi) - 1) * 100))
    print("  D 4096: + Spark %.1f..%.1f ms = %.1f..%.1f tok/s, ws alone %.1f..%.1f tok/s while it still pages: a tie [derived]" %
          (mean(LOOK2_B10_4096_MS) - s_hi, mean(LOOK2_B10_4096_MS) - s_lo, 1000 / (mean(LOOK2_B10_4096_MS) - s_lo), 1000 / (mean(LOOK2_B10_4096_MS) - s_hi), 1000 / LOOK2_A4096_MS[0], 1000 / LOOK2_A4096_MS[1]))
    # prefill: the block rides the TCP control channel; CX TCP against 10GbE shortens the request and the reply per layer-pass
    req_mb, rep_mb = 3.0, 14.1
    save_pass = (req_mb / 1.24 + rep_mb / 1.24) - (req_mb / (TCP_CX_GBPS["ws->Spark"][0] / 8) + rep_mb / (TCP_CX_GBPS["Spark->ws"][0] / 8))   # ms per layer-pass
    for P, passes in ((512, 1), (4096, 8)):
        t_b = P / mean(LOOK2_PP_B10[P])
        t_a = P / mean(LOOK2_PP_A[P])
        sv = LAYERS * passes * save_pass / 1e3
        print("  prefill P %4d: ws alone %.0f pp, + Spark on 10GbE %.0f pp; the CX TCP block saves %.1f ms a layer-pass (<= %.2f s if serial) -> %.0f..%.0f pp against %.0f: %+.0f..%+.0f%% [derived]" %
              (P, mean(LOOK2_PP_A[P]), mean(LOOK2_PP_B10[P]), save_pass, sv, P / t_b, P / (t_b - sv), mean(LOOK2_PP_A[P]),
               (P / (t_b) / mean(LOOK2_PP_A[P]) - 1) * 100, (P / (t_b - sv) / mean(LOOK2_PP_A[P]) - 1) * 100))
    rdma1125_main()
    print("  where the Spark wins: A's paged bytes, a paged slot costs 15.4 MB / 5.7 GB/s = 2.7 ms against a node slot ~0.15 ms: the gain scales with the bytes ws alone pages (the cold first request, D 4096 before the page cache holds the paged set, a quant past host RAM + the card)")


# --- the 2026-11-25 RDMA anchor (ws 5090 + Spark GB10 over the CX link, RDMA, bq3km, ctx 16384, D 512, n_predict 64) ---
# bloomery rounds rdmapp3 (per-layer and per-trip stamps, probe binaries) and rdmapp4 (the listed pass); untimed looks, lease free,
# 5090 gate lock held. ms/token of request 1 (cold) and request 2 (warm) of one server. [measured] unless marked.
R25_A_MS = (20.53, 15.89)          # ws alone, place a
R25_B_MS = (31.94, 22.39)          # + Spark, node 5,596 experts, each layer's GB10 work enqueued at the TCP frame
R25_B_LISTED_MS = (20.21, 17.36)   # + Spark, the pass's node frames sent with its first go (bloomery 424faf3a0)
R25_TRIPS = 35.5                   # layers with a node pick a step
R25_HOST_LEG_MS = (8.56, 5.62)     # B's host leg a step (hidden under the node leg in B)
R25_A_HOST_LEG_MS = (14.39, 9.76)  # A's host leg a step (exposed: W = host + ~105 us a layer)
R25_FRAME_US = (111.0, 605.0)      # Spark: go landed (RDMA) -> TCP frame read, median per look; varies look to look
R25_API_US = (56.0, 97.0)          # Spark: frame read -> enqueue end
R25_GB10_US = 197.0                # enqueue end -> done posted: 2.45 picks x 16.77 MB / 209 GB/s [derived] = the bandwidth floor
R25_WIRE_US = 11.0                 # wire + pump, both ways


def rdma1125_main():
    print("== the 2026-11-25 RDMA anchor [measured looks, untimed] ==")
    print("  ms/token r1 / r2: ws alone %.2f / %.2f; + Spark (frame-gated) %.2f / %.2f; + Spark (listed pass) %.2f / %.2f" %
          (*R25_A_MS, *R25_B_MS, *R25_B_LISTED_MS))
    lo = R25_FRAME_US[0] + R25_API_US[0] + R25_GB10_US + R25_WIRE_US
    hi = R25_FRAME_US[1] + R25_API_US[1] + R25_GB10_US + R25_WIRE_US
    print("  a node trip, frame-gated: frame %.0f..%.0f + API %.0f..%.0f + GB10 %.0f + wire %.0f = %.0f..%.0f us; the 11-17 model's ~150 us missed the frame and the API" %
          (*R25_FRAME_US, *R25_API_US, R25_GB10_US, R25_WIRE_US, lo, hi))
    hidden = R25_GB10_US + R25_WIRE_US
    print("  listed pass: the frame and the API sit under the layers before, a trip -> %.0f us; x %.1f trips saves %.1f..%.1f ms a step [derived]" %
          (hidden, R25_TRIPS, R25_TRIPS * (lo - hidden) / 1e3, R25_TRIPS * (hi - hidden) / 1e3))
    print("  listed r2 %.2f against ws alone %.2f: %+.2f ms left; r1 - r2 = %.2f ms ~ the host leg's r1 - r2 %.2f: the host leg is on the path again" %
          (R25_B_LISTED_MS[1], R25_A_MS[1], R25_B_LISTED_MS[1] - R25_A_MS[1], R25_B_LISTED_MS[0] - R25_B_LISTED_MS[1], R25_HOST_LEG_MS[0] - R25_HOST_LEG_MS[1]))


def _balance_f(front_ms):
    lo, hi = 0.0, 0.95
    for _ in range(40):
        mid = (lo + hi) / 2.0
        m = calibrate_m(front_ms)
        host = HOST_SLOT_US * m * (1 - mid)
        tier = sum(w * tier_leg_us(k) for k, w in enumerate(_poisson(m * mid)))
        lo, hi = (mid, hi) if host > tier else (lo, mid)
    return (lo + hi) / 2.0


def main():
    if "--rdma" in sys.argv:
        rdma_main()
        return
    print("decode, tok/s (1000/warm step ms); ws alone plan a warm %.1f (p50 over the run %.1f)" % (1000 / STEP_A_MS, 1000 / STEP_A_P50_MS))
    for a in (A_RTT_FLOOR_US, 110, *A_ENGINE_US):
        s = decode_split(a)
        print("  experts split per layer, a = %3d us: step %.1f ms -> %.1f tok/s" % (a, s, 1000 / s))
    for pl in (0.5, 0.75, 1.0):
        s = decode_layer_pipeline(10, pl)
        print("  Spark holds 10 whole layers at %.2f ms/layer: step %.1f ms -> %.1f tok/s [derived]" % (pl, s, 1000 / s))
    print("decode, k streams together (aggregate tok/s) [derived]")
    for k in (1, 2, 4):
        s0, t0 = decode_streams(k, 0, False)
        s1, t1 = decode_streams(k, 200, True)
        s2, t2 = decode_streams(k, 52, True)
        print("  k=%d: ws alone step %.1f ms %.0f tok/s | +Spark a 200 us: %.1f ms %.0f tok/s | a 52 us: %.1f ms %.0f tok/s" % (k, s0, t0, s1, t1, s2, t2))
    print("decode at a bigger quant than the box holds [derived]")
    print("  breakeven: the node's flat %.1f ms a step equals the NVMe term at %.0f GB short [derived]" % (decode_split(175) - STEP_A_MS, (decode_split(175) - STEP_A_MS) / NVME_MS_PER_GB_SHORT))
    for bpw, name, res in ((3.06, "UD-IQ3_XXS (395 GB file, 233 GB resident: inventory 2026-11-05)", 233.0), (3.9, "UD-Q4_K_XL (501 GB file, ~340 GB resident)", 340.0), (4.25, "IQ4_XS", None), (4.85, "Q4_K_M", None)):
        f, m, wa, ws = decode_bigger_quant(bpw, resident_gb=res)
        fits = "fits ws+Spark" if m <= NODE_TIER_GB else "does NOT fit the Spark's %.0f GB either" % NODE_TIER_GB
        print("  %s ~%.0f GB (%.0f GB past the box, %s): ws alone %.1f ms -> %.1f tok/s (NVMe pages) | ws+Spark %.1f ms -> %.1f tok/s" % (name, f, m, fits, wa, 1000 / wa, ws, 1000 / ws))
    print("other MoEs at a quant past the box (total B, active B, bpw) [derived, bandwidth model]")
    for name, tb, ab, bpw in (("V4.1-Flash IQ4_XS", 753, 22, 4.25), ("Mistral Large 4 1T-A52B ~3 bpw", 1000, 52, 3.0),
                              ("Muse-Spark-Open 816B-A42B ~3.4 bpw", 816, 42, 3.4), ("Kimi K2.x 1T-A32B ~3 bpw", 1000, 32, 3.0),
                              ("DeepSeek V4-Pro 1.6T-A49B ~2 bpw", 1600, 49, 2.0)):
        f, m, wa, ws = decode_other_model(tb, ab, bpw)
        fit = "fits" if m <= NODE_TIER_GB else "too big for the node"
        print("  %-36s ~%4.0f GB, %3.0f GB past the box (%s): ws alone %.0f tok/s | ws+Spark %.0f tok/s" % (name, f, m, fit, 1000 / wa, 1000 / ws))
    print("prefill, pp tok/s at P 512; ws alone plan a = %.0f" % PP_A)
    for p, cut in ((512, 512), (1024, 512), (2048, 512), (4096, 512), (512, 256), (512, 128)):
        pp, n = prefill_passes(p, cut)
        print("  plan a, P %4d cut at %3d (%d passes): %.0f [derived]" % (p, cut, n, pp))
    print("  sparkroom 2026-11-05: 190 GB room, 27.4 GB on NVMe: ws alone 27.5-28.5 tok/s(p50), warm 39; +Spark 35-37, warm 37")
    for warm in (0.0, 0.5, 0.8):
        print("  host reads the node's experts from the file, cache %.0f %% warm: %.0f" % (warm * 100, prefill_host_reads_node(warm)))
    for nb, name in ((4, "f32"), (2, "bf16")):
        pp, leg = prefill_node_computes(nb)
        print("  node computes its block, %s rows back: node leg %.0f ms a layer -> %.0f (%+.0f %%) [derived]" % (name, leg, pp, (pp / PP_A - 1) * 100))
    if "--check" in sys.argv:
        print("check: sitting 07:40 node arm warm step 26.4-27.0 ms; model at a 175-240 us: %.1f-%.1f ms" % (decode_split(175), decode_split(240)))
        print("check: sitting 06:55/07:40 node arm pp 28-69; model cache 0-80 %% warm: %.0f-%.0f" % (prefill_host_reads_node(0), prefill_host_reads_node(0.8)))


if __name__ == "__main__":
    main()
