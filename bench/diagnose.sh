#!/bin/bash
# 诊断 raft 集群状态
cd /mnt/d/project/cache/KVstorageBaseRaft-cpp/bin
pkill -f raftCoreRun 2>/dev/null || true
sleep 2
rm -f test.conf
setsid ./raftCoreRun -n 3 -f test.conf > /tmp/raft_diag.log 2>&1 < /dev/null &
echo "raft cluster started, pid=$!"
echo "等待 12 秒让集群完成 leader 选举..."
sleep 12

echo ""
echo "=== 节点配置 ==="
cat test.conf 2>/dev/null

echo ""
echo "=== 集群日志关键信息 ==="
echo "--- leader 选举 ---"
grep -i "leader\|election\|vote\|term" /tmp/raft_diag.log | tail -20

echo ""
echo "--- 心跳 ---"
grep -i "heartbeat\|doHeartBeat\|Leader" /tmp/raft_diag.log | tail -10

echo ""
echo "--- 错误信息 ---"
grep -i "error\|fail\|timeout\|disconnect" /tmp/raft_diag.log | tail -10

echo ""
echo "=== 进程状态 ==="
pgrep -af raftCoreRun

echo ""
echo "=== 运行 callerMain（超时30秒）==="
timeout 30 ./callerMain 2>&1 | tail -10
RESULT=$?
echo ""
if [ $RESULT -eq 124 ]; then
    echo "callerMain 超时挂死！"
elif [ $RESULT -eq 0 ]; then
    echo "callerMain 正常完成"
else
    echo "callerMain 异常退出，code=$RESULT"
fi

echo ""
echo "=== 停止集群 ==="
pkill -f raftCoreRun 2>/dev/null || true
