#!/bin/bash
# 分析火焰图中的性能瓶颈分布
FOLDED=/tmp/raft_perf/perf.folded

if [ ! -f "$FOLDED" ]; then
    echo "ERROR: $FOLDED 不存在，请先运行 perf 测试"
    exit 1
fi

TOTAL=$(awk '{s+=$NF} END{print s}' "$FOLDED")
echo "总采样数: $TOTAL"
echo ""

# 按类别统计
echo "=== 性能瓶颈分布 ==="
echo ""

KV=$(grep -iE 'skipList|skip_list|insert_set|search_element|display_list|ExecuteAppendOp|ExecuteGetOp|ExecutePutOp|ReadSnapShot' "$FOLDED" | awk '{s+=$NF} END{print s}')
echo "KV引擎(skipList): $KV samples ($(( KV * 100 / TOTAL ))%)"

RAFT=$(grep -iE 'Raft::|AppendEntries|RequestVote|applier|doHeartBeat|leaderSend|sendAppend|persist|getState|Start\(' "$FOLDED" | awk '{s+=$NF} END{print s}')
echo "Raft共识逻辑: $RAFT samples ($(( RAFT * 100 / TOTAL ))%)"

NET=$(grep -iE 'recv|send|connect|tcp_|inet_|sock_|epoll|entry_SYSCALL|do_syscall' "$FOLDED" | awk '{s+=$NF} END{print s}')
echo "网络IO(recv/send/TCP): $NET samples ($(( NET * 100 / TOTAL ))%)"

PB=$(grep -iE 'protobuf|MessageLite|Arena|WireFormat|Serialize|ParseFrom|ByteSize|CodedOutput|CodedInput' "$FOLDED" | awk '{s+=$NF} END{print s}')
echo "Protobuf序列化: $PB samples ($(( PB * 100 / TOTAL ))%)"

STR=$(grep -iE 'basic_string|__cxx11|resize|_M_create|_M_replace|assign|length|char_traits' "$FOLDED" | awk '{s+=$NF} END{print s}')
echo "字符串操作: $STR samples ($(( STR * 100 / TOTAL ))%)"

SCHED=$(grep -iE 'schedule|pick_next|put_prev|raw_spin|_raw_spin|wait_woken|schedule_timeout|__schedule' "$FOLDED" | awk '{s+=$NF} END{print s}')
echo "CPU调度/锁: $SCHED samples ($(( SCHED * 100 / TOTAL ))%)"

MEM=$(grep -iE 'malloc|free|kmem_cache|alloc|_alloc_|operator new|operator delete' "$FOLDED" | awk '{s+=$NF} END{print s}')
echo "内存分配: $MEM samples ($(( MEM * 100 / TOTAL ))%)"

RPC=$(grep -iE 'MprpcChannel|RpcProvider|mprpcchannel|rpcprovider|RpcHeader|newConnect' "$FOLDED" | awk '{s+=$NF} END{print s}')
echo "RPC框架开销: $RPC samples ($(( RPC * 100 / TOTAL ))%)"

echo ""
echo "=== callerMain 调用栈中的关键路径占比 ==="
echo ""
echo "--- Clerk::Get 调用栈 ---"
GET_TOTAL=$(grep 'Clerk::Get' "$FOLDED" | awk '{s+=$NF} END{print s}')
echo "Clerk::Get 总计: $GET_TOTAL samples"
GET_RECV=$(grep 'Clerk::Get.*recv' "$FOLDED" | awk '{s+=$NF} END{print s}')
echo "  其中 recv等待: $GET_RECV samples ($(( GET_RECV * 100 / (GET_TOTAL+1) ))%)"
GET_PB=$(grep 'Clerk::Get.*protobuf\|Clerk::Get.*MessageLite\|Clerk::Get.*Arena\|Clerk::Get.*Serialize\|Clerk::Get.*ParseFrom' "$FOLDED" | awk '{s+=$NF} END{print s}')
echo "  其中 protobuf: $GET_PB samples ($(( GET_PB * 100 / (GET_TOTAL+1) ))%)"

echo ""
echo "--- Clerk::Put 调用栈 ---"
PUT_TOTAL=$(grep 'Clerk::Put' "$FOLDED" | awk '{s+=$NF} END{print s}')
echo "Clerk::Put 总计: $PUT_TOTAL samples"
PUT_RECV=$(grep 'Clerk::Put.*recv' "$FOLDED" | awk '{s+=$NF} END{print s}')
echo "  其中 recv等待: $PUT_RECV samples ($(( PUT_RECV * 100 / (PUT_TOTAL+1) ))%)"
