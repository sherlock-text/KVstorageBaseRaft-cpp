#!/bin/bash
# 检查 raft 集群状态
BIN=/mnt/d/project/cache/KVstorageBaseRaft-cpp/bin
RAFT_LOG=/tmp/raft_check.log

cd "$BIN"
rm -f test.conf
echo "启动 raft 集群..."
setsid ./raftCoreRun -n 3 -f test.conf > "$RAFT_LOG" 2>&1 < /dev/null &
echo "pid=$!"

# 等待 20 秒，确保所有节点都启动
echo "等待 20 秒..."
sleep 20

echo ""
echo "=== test.conf ==="
cat test.conf 2>/dev/null

echo ""
echo "=== 监听端口 ==="
ss -tlnp 2>/dev/null | grep 127.0.0.1

echo ""
echo "=== RpcProvider 启动次数（应为3）==="
grep -c "RpcProvider start service" "$RAFT_LOG" 2>/dev/null

echo ""
echo "=== 各节点启动信息 ==="
grep "RpcProvider start service" "$RAFT_LOG" 2>/dev/null

echo ""
echo "=== Leader 选举 ==="
grep "Leader:" "$RAFT_LOG" 2>/dev/null | head -5

echo ""
echo "=== 连接失败次数 ==="
grep -c "connect fail" "$RAFT_LOG" 2>/dev/null

echo ""
echo "=== 进程状态 ==="
pgrep -af raftCoreRun

# 测试单次 Put+Get
echo ""
echo "=== 测试单次 Put+Get ==="
timeout 15 bash -c '
cd /mnt/d/project/cache/KVstorageBaseRaft-cpp/bin
cat > /tmp/test_single.cpp << "EOFCPP"
#include <iostream>
#include "clerk.h"
int main() {
    Clerk client;
    client.Init("test.conf");
    client.Put("testkey", "testvalue");
    std::string val = client.Get("testkey");
    std::printf("Get result: %s\n", val.c_str());
    return 0;
}
EOFCPP
' 2>&1 || echo "单次测试跳过（需要编译）"

# 直接用 callerMain 测试（跑 10 次就行）
echo ""
echo "=== callerMain 小规模测试（改回 10 次）==="
# 临时修改 caller 跑 10 次的方案：直接用 timeout 限制
echo "当前 caller.cpp 是 5000 次，用 timeout 5 秒测试..."
timeout 8 ./callerMain 2>&1 | tail -5
RESULT=$?
if [ $RESULT -eq 124 ]; then
    echo "callerMain 8 秒内未完成（5000 次太多）"
elif [ $RESULT -eq 0 ]; then
    echo "callerMain 完成"
else
    echo "callerMain 退出码: $RESULT"
fi

echo ""
echo "=== 停止集群 ==="
pkill -9 -f raftCoreRun 2>/dev/null || true
