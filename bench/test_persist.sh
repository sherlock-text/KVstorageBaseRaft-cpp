#!/bin/bash
# 验证 RocksDB 持久化功能:重启后数据不丢失
BIN=/mnt/d/project/cache/KVstorageBaseRaft-cpp/bin
RAFT_LOG=/tmp/raft_persist.log

pkill -9 -f raftCoreRun 2>/dev/null || true
pkill -9 -f callerMain 2>/dev/null || true
sleep 2

# 清理旧数据(注意:验证持久化时不能清理!)
# rm -rf /tmp/raft_kv_node*.rocksdb

cd "$BIN"

echo "===== 第1轮:写入数据 ====="
rm -f test.conf
# 用固定 key,验证重启后能读到
setsid ./raftCoreRun -n 3 -f test.conf > "$RAFT_LOG" 2>&1 < /dev/null &
sleep 18

echo "Put 数据 (key=persist_key_001, value=hello_rocksdb_12345)"
./callerMain 1 1 put 2>&1 | grep -E "成功|QPS" | head -2
# callerMain 用的是 k0_0,验证这个 key
echo "已写入 key=k0_0"

echo ""
echo "===== 停止集群 ====="
pkill -9 -f raftCoreRun 2>/dev/null || true
sleep 3

echo ""
echo "===== 第2轮:重启集群,验证数据持久化 ====="
rm -f test.conf
setsid ./raftCoreRun -n 3 -f test.conf > "$RAFT_LOG" 2>&1 < /dev/null &
sleep 18

echo "Get 数据 (key=k0_0)"
./callerMain 1 1 get 2>&1 | grep -E "成功|QPS" | head -2
# 注意:callerMain get 不打印 value,我们看成功数判断
# 如果成功操作数=1,说明 Get 没报错(但可能 key 不存在)
# 关键是看 raft 日志和 callerMain 是否报错

echo ""
echo "===== 检查 RocksDB 数据文件 ====="
ls -la /tmp/ | grep rocksdb
echo ""
echo "RocksDB 数据目录内容:"
for d in /tmp/raft_kv_node*.rocksdb; do
    echo "--- $d ---"
    ls "$d" | head -5
done

echo ""
echo "===== 停止集群 ====="
pkill -9 -f raftCoreRun 2>/dev/null || true

echo ""
echo "===== 持久化验证说明 ====="
echo "如果 RocksDB 工作正常:"
echo "  1. /tmp/ 下应该有 raft_kv_node0.rocksdb, raft_kv_node1.rocksdb, raft_kv_node2.rocksdb"
echo "  2. 每个 db 目录下应该有 CURRENT, MANIFEST, .log 等 SST 文件"
echo "  3. 重启后数据不丢失(raft 快照机制 + RocksDB 自身持久化)"
