#!/bin/bash
# 简化版 perf 测试
set -e

BIN=/mnt/d/project/cache/KVstorageBaseRaft-cpp/bin
PERF_DIR=/tmp/raft_perf
FG=/opt/FlameGraph

# 清理
pkill -9 -f raftCoreRun 2>/dev/null || true
pkill -9 -f callerMain 2>/dev/null || true
sleep 2
rm -rf "$PERF_DIR"
mkdir -p "$PERF_DIR"
cd "$BIN"
rm -f test.conf

# 启动集群
echo "=== 启动 raft 集群 ==="
setsid ./raftCoreRun -n 3 -f test.conf > "$PERF_DIR/raft.log" 2>&1 < /dev/null &
echo "等待 12 秒..."
sleep 12

echo "=== 配置 ==="
cat test.conf

echo "=== leader 状态 ==="
grep -c "Leader:" "$PERF_DIR/raft.log" || true
grep "Leader:" "$PERF_DIR/raft.log" | tail -2

# perf 采集
echo "=== perf record callerMain ==="
perf record -F 99 -g --call-graph dwarf -o "$PERF_DIR/perf.data" ./callerMain 2>&1 | tail -5

echo "=== 停止集群 ==="
pkill -9 -f raftCoreRun 2>/dev/null || true

# 生成火焰图
echo "=== 生成火焰图 ==="
cd "$PERF_DIR"
perf script -i perf.data > perf.script 2>&1
"$FG/stackcollapse-perf.pl" perf.script > perf.folded 2>&1
"$FG/flamegraph.pl" --title "Raft callerMain 50000 Put+Get" --width 1400 perf.folded > raft_flamegraph.svg 2>&1

echo "=== 结果 ==="
ls -lh "$PERF_DIR"/*.svg "$PERF_DIR"/perf.data
echo "采样数: $(awk '{s+=$NF} END{print s}' perf.folded)"

# 复制到 Windows 路径
cp raft_flamegraph.svg "$BIN/../bench/raft_flamegraph.svg"
echo "SVG 已复制到 bench/raft_flamegraph.svg"
