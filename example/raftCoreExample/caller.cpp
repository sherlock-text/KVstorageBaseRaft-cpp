//
// Created by swx on 23-6-4.
//
// 异步 pipeline 优化版本:
//   - 多线程并发提交 Put/Get 请求,重叠网络等待时间
//   - raft 保证线性一致性,多 Clerk 并发安全
//
#include <atomic>
#include <chrono>
#include <cstdio>
#include <functional>
#include <iostream>
#include <thread>
#include <vector>
#include "clerk.h"
#include "util.h"

// 每个 worker 线程独立使用一个 Clerk 实例
// (避免 Clerk 内部 requestId 递增的锁竞争)
void worker(int workerId, int opsPerWorker, std::atomic<int>& leaderHint,
            std::atomic<long>& totalNs, std::atomic<int>& successCnt, std::string mode) {
  Clerk client;
  client.Init("test.conf");
  // 共享 leader 提示,减少 "wrong leader" 重试
  int hint = leaderHint.load(std::memory_order_relaxed);
  client.m_recentLeaderId = hint;

  auto t0 = std::chrono::steady_clock::now();
  int ok = 0;
  for (int i = 0; i < opsPerWorker; i++) {
    std::string key = "k" + std::to_string(workerId) + "_" + std::to_string(i);
    if (mode == "put") {
      client.Put(key, std::to_string(i));
      ok += 1;
    } else if (mode == "get") {
      client.Get(key);
      ok += 1;
    } else {
      // putget 模式
      client.Put(key, std::to_string(i));
      client.Get(key);
      ok += 2;
    }
  }
  auto t1 = std::chrono::steady_clock::now();
  totalNs += std::chrono::duration_cast<std::chrono::nanoseconds>(t1 - t0).count();
  successCnt += ok;
  // 更新 leader 提示给其他 worker
  leaderHint.store(client.m_recentLeaderId, std::memory_order_relaxed);
}

int main(int argc, char* argv[]) {
  int numWorkers = (argc >= 2) ? atoi(argv[1]) : 8;        // 默认 8 个并发线程
  int totalOps = (argc >= 3) ? atoi(argv[2]) : 5000;        // 默认总共 5000 次 Put+Get
  // 第4个参数:模式 putget(默认) / put / get
  std::string mode = (argc >= 4) ? argv[3] : "putget";

  if (totalOps < numWorkers) numWorkers = totalOps;
  int opsPerWorker = totalOps / numWorkers;

  std::printf("===== 异步 Pipeline QPS 测试 =====\n");
  std::printf("并发线程数: %d\n", numWorkers);
  std::printf("每线程操作数: %d\n", opsPerWorker);
  std::printf("模式: %s\n", mode.c_str());
  std::printf("总操作数: %d\n", numWorkers * opsPerWorker);
  std::printf("等待集群稳定 3 秒...\n");
  std::this_thread::sleep_for(std::chrono::seconds(3));

  std::atomic<int> leaderHint(0);
  std::atomic<long> totalNs(0);
  std::atomic<int> successCnt(0);

  auto start = now();

  std::vector<std::thread> threads;
  for (int i = 0; i < numWorkers; i++) {
    threads.emplace_back(worker, i, opsPerWorker, std::ref(leaderHint),
                         std::ref(totalNs), std::ref(successCnt), mode);
  }
  for (auto& t : threads) t.join();

  auto end = now();
  auto elapsedMs = std::chrono::duration_cast<std::chrono::milliseconds>(end - start).count();
  int totalSuccess = successCnt.load();

  std::printf("\n===== 测试结果 =====\n");
  std::printf("成功操作数: %d / %d\n", totalSuccess, numWorkers * opsPerWorker);
  std::printf("墙钟总耗时: %ld ms\n", elapsedMs);
  if (elapsedMs > 0) {
    double qps = totalSuccess * 1000.0 / elapsedMs;
    std::printf("QPS: %.2f ops/s\n", qps);
  }
  return 0;
}