#!/bin/bash
echo "=== folded 文件前 20 行 ==="
head -20 /tmp/raft_perf/perf.folded
echo ""
echo "=== 总采样数 ==="
awk '{s+=$NF} END {print s" samples"}' /tmp/raft_perf/perf.folded
echo ""
echo "=== Top 15 热点（按叶子函数累计采样数）==="
# 提取每行最后一个函数名（分号后的部分）和采样数（最后一列）
# 然后按函数名聚合采样数，排序
awk '{
    n = split($0, parts, " ")
    samples = parts[n]
    line = $0
    sub(/ [0-9]+$/, "", line)
    # 取最后一个分号后的函数名
    nf = split(line, funcs, ";")
    leaf = funcs[nf]
    count[leaf] += samples
}
END {
    for (f in count) printf "%8d  %s\n", count[f], f
}' /tmp/raft_perf/perf.folded | sort -rn | head -15
echo ""
echo "=== Top 10 完整调用栈（按采样数）==="
sort -t' ' -k2 -rn /tmp/raft_perf/perf.folded | head -10
