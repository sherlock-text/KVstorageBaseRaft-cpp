#!/bin/bash
# 启动 raft 集群，等待 10 秒，打印状态
cd /mnt/d/project/cache/KVstorageBaseRaft-cpp/bin
pkill -f raftCoreRun 2>/dev/null || true
sleep 2
rm -f test.conf
setsid ./raftCoreRun -n 3 -f test.conf > /tmp/raft_test.log 2>&1 < /dev/null &
echo "raft cluster started, pid=$!"
sleep 10
echo "===test.conf==="
cat test.conf 2>/dev/null
echo "===raft log tail==="
tail -30 /tmp/raft_test.log
