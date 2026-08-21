#!/bin/bash
# Raft 集群 QPS 测试(异步 pipeline 版)
# 用法: bash test_qps.sh [并发线程数] [总操作数]
#   默认: 8 线程, 5000 次 Put+Get

BIN=/mnt/d/project/cache/KVstorageBaseRaft-cpp/bin
RAFT_LOG=/tmp/raft_qps.log
CALLER_LOG=/tmp/caller_qps.log

WORKERS=${1:-8}
TOTAL_OPS=${2:-5000}

# 1. 清理
pkill -9 -f raftCoreRun 2>/dev/null || true
pkill -9 -f callerMain 2>/dev/null || true
sleep 2

# 2. 启动 raft 集群
cd "$BIN"
rm -f test.conf
echo "===== 启动 Raft 集群(3 节点)====="
setsid ./raftCoreRun -n 3 -f test.conf > "$RAFT_LOG" 2>&1 < /dev/null &
echo "等待 20 秒确保所有节点启动..."
sleep 20

# 验证集群
PORTS=$(ss -tlnp 2>/dev/null | grep -c 127.0.0.1)
echo "监听端口数: $PORTS(应为3)"
CONN_FAIL=$(grep -c "connect fail" "$RAFT_LOG" 2>/dev/null || echo 0)
echo "连接失败次数: $CONN_FAIL"

if [ "$PORTS" -lt 3 ]; then
    echo "ERROR: 集群不健康,终止测试"
    pkill -9 -f raftCoreRun 2>/dev/null
    exit 1
fi

# 3. 运行 QPS 测试
echo ""
echo "===== 运行 QPS 测试 ====="
echo "命令: ./callerMain $WORKERS $TOTAL_OPS"
echo ""
./callerMain $WORKERS $TOTAL_OPS 2>&1 | tee "$CALLER_LOG"
EXIT_CODE=$?

# 4. 停止集群
echo ""
echo "===== 停止 Raft 集群 ====="
pkill -9 -f raftCoreRun 2>/dev/null || true

echo ""
if [ $EXIT_CODE -eq 0 ]; then
    echo "===== 测试成功完成 ====="
else
    echo "===== 测试失败,退出码: $EXIT_CODE ====="
    tail -10 "$RAFT_LOG"
fi
