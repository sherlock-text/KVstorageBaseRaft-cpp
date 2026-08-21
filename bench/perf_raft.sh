#!/bin/bash
# Raft 集群性能测试 + perf 火焰图采集脚本
# 用法: sudo bash perf_raft.sh
set -e

PROJECT_ROOT="/mnt/d/project/cache/KVstorageBaseRaft-cpp"
BIN_DIR="$PROJECT_ROOT/bin"
# 关键：perf.data 必须写到 WSL 本地文件系统，写到 /mnt/d 会报 Bad address
PERF_DIR="/tmp/raft_perf"
FLAMEGRAPH_DIR="/opt/FlameGraph"

mkdir -p "$PERF_DIR"
cd "$BIN_DIR"

echo "===== [1/6] 清理旧进程和旧数据 ====="
pkill -f raftCoreRun 2>/dev/null || true
pkill -f callerMain 2>/dev/null || true
sleep 2
rm -f test.conf
rm -f "$PERF_DIR"/*.svg "$PERF_DIR"/*.folded "$PERF_DIR"/*.data "$PERF_DIR"/*.script 2>/dev/null || true

echo "===== [2/6] 启动 Raft 集群（3 节点，后台运行）====="
setsid ./raftCoreRun -n 3 -f test.conf > "$PERF_DIR/raft_cluster.log" 2>&1 < /dev/null &
RAFT_PID=$!
echo "Raft 集群主进程 PID: $RAFT_PID"
sleep 10

# 检查集群是否启动成功
if [ ! -f test.conf ]; then
    echo "ERROR: test.conf 未生成，raft 启动失败"
    cat "$PERF_DIR/raft_cluster.log" | tail -20
    exit 1
fi

echo "节点配置："
cat test.conf
echo ""

echo "===== [3/6] perf record 采集 callerMain 性能数据 ====="
# -F 99: 采样频率 99Hz（约10ms一次）
# -g: 记录调用栈
# --call-graph dwarf: 用 dwarf 展开调用栈（最准确）
# 写到 /tmp，避免 /mnt/d 写入问题
perf record -F 99 -g --call-graph dwarf -o "$PERF_DIR/perf.data" \
    ./callerMain 2>&1 | tail -15

echo ""
echo "===== [4/6] 停止 Raft 集群 ====="
pkill -f raftCoreRun 2>/dev/null || true
sleep 1

echo "===== [5/6] 生成火焰图 ====="
cd "$PERF_DIR"

if [ ! -f perf.data ]; then
    echo "ERROR: perf.data 未生成"
    exit 1
fi

echo "perf.data 大小：$(du -h perf.data | cut -f1)"

# 解析 perf.data
echo "正在解析 perf.data ..."
perf script -i perf.data > perf.script 2>&1

if [ ! -s perf.script ]; then
    echo "ERROR: perf.script 为空，采样失败"
    exit 1
fi

echo "调用栈行数: $(wc -l < perf.script)"

# 生成 folded 调用栈
echo "生成 folded 调用栈 ..."
"$FLAMEGRAPH_DIR/stackcollapse-perf.pl" perf.script > perf.folded 2>&1

if [ ! -s perf.folded ]; then
    echo "ERROR: perf.folded 为空"
    exit 1
fi

echo "folded 行数: $(wc -l < perf.folded)"

# 生成火焰图 SVG
echo "生成 SVG 火焰图 ..."
"$FLAMEGRAPH_DIR/flamegraph.pl" --title "Raft Cluster callerMain (500 Put+Get)" \
    --width 1400 --height 32 \
    perf.folded > raft_flamegraph.svg 2>&1

# 额外生成 CPU 着色版
"$FLAMEGRAPH_DIR/flamegraph.pl" --cp --title "Raft CPU FlameGraph" \
    perf.folded > raft_flamegraph_cpu.svg 2>&1 || true

echo ""
echo "===== [6/6] 性能测试完成 ====="
echo ""
echo "输出文件:"
ls -lh "$PERF_DIR"/*.svg "$PERF_DIR"/perf.data 2>/dev/null
echo ""
echo "=== 性能热点 Top 10 (按采样次数排序) ==="
sort -rn perf.folded | head -10 | while IFS= read -r line; do
    samples="${line##* }"
    func="${line% *}"
    func="${func##*;}"
    printf "  %6s samples | %s\n" "$samples" "$func"
done
echo ""
echo "火焰图 SVG 文件路径："
echo "  WSL: $PERF_DIR/raft_flamegraph.svg"
echo "  Windows 路径：在资源管理器输入 \\\\wsl$\\Ubuntu$tmp\\raft_perf\\raft_flamegraph.svg"
echo ""
echo "提示：用浏览器打开 SVG 文件，可以缩放、点击展开"
