# KVstorageBaseRaft-cpp

## Project description

This project is a distributed key-value storage database built in C++20, based on the Raft consensus algorithm. It implements a complete Raft cluster with leader election, log replication, and snapshot mechanisms, providing a strongly consistent KV storage service.

### Architecture

The project is organized into a layered architecture:

- **raftCore**: The Raft algorithm core, including leader election, heartbeat, log replication, and snapshot. It also contains the KV server layer that connects the Raft node with the state machine.
- **raftRpcPro**: Raft business-layer Protobuf protocol definitions, including node-to-node communication (`AppendEntries`, `RequestVote`, `InstallSnapshot`) and client-to-server communication (`Get`, `PutAppend`).
- **rpc**: A general-purpose RPC communication framework based on muduo and Protobuf. It provides `RpcProvider` (server side) and `MprpcChannel` (client side), decoupled from the Raft business logic.
- **fiber**: A self-developed coroutine library (monsoon namespace) based on `ucontext`, providing coroutine scheduling, IO manager (epoll), timer, and hook for blocking IO functions.
- **raftClerk**: The client Clerk implementation, exposing `Get`/`Put`/`Append` APIs and automatically retrying on the wrong leader.
- **skipList**: The storage engine. Originally an in-memory skip list, now replaced by RocksDB for persistence and large data capacity.
- **common**: Common utilities, including `DEFER` macro, `DPrintf` logging, `LockQueue` thread-safe queue, and serialization helpers.

### Key Features

- **Raft Consensus**: Full implementation of the Raft algorithm with leader election, log replication, and snapshot installation.
- **RocksDB Storage**: Uses RocksDB (LSM Tree) as the storage engine, supporting data persistence, large data capacity (TB-level), and range queries. Bloom Filter is enabled to accelerate point lookups.
- **Self-developed RPC Framework**: A general-purpose RPC framework based on muduo + Protobuf, supporting the Protobuf Service mechanism and decoupled from business logic.
- **Coroutine Library**: A self-developed coroutine library based on `ucontext`, used for scheduling Raft election, heartbeat, and apply coroutines.
- **Async Pipeline**: The client supports multi-threaded async pipeline requests, overlapping network wait time and improving QPS.

### Performance Benchmark

The project was profiled using `perf` and flame graphs to identify performance bottlenecks. After optimization (async pipeline, long connection, disabling debug logs), the QPS improved from 20 to 70+ (3.5x improvement).

| Configuration | QPS | Notes |
|---------------|-----|-------|
| Baseline (sync, 1 thread) | 20 | Original implementation |
| Optimized (async, 4 threads) | 70 | 3.5x improvement |
| Optimized (async, 8 threads) | 65 | Leader commit becomes bottleneck |

### Performance Bottleneck Analysis (from perf flame graph)

| Component | Proportion | Description |
|-----------|-----------|-------------|
| Network IO (recv/send) | ~45% | TCP receive/send and waiting |
| Protobuf serialization | ~25% | Serialization/deserialization overhead |
| CPU scheduling | ~15% | Waiting for network |
| String/memory operations | ~10% | String operations and memory allocation |
| RPC framework | ~3% | RPC framework overhead |
| Raft consensus | ~2% | Raft algorithm logic |
| KV engine (RocksDB) | <1% | Storage engine overhead |

## Project environment

This project is using wsl to run. Using this command to run the linux system:

```cmd
wsl -d Ubuntu
```

check the version of linux system:

```cmd
lsb_release -a
```

No LSB modules are available.     
Distributor ID: Ubuntu
Description:    Ubuntu 24.04.3 LTS
Release:        24.04
Codename:       noble

```cmd
g++ --version
```

g++ (Ubuntu 13.3.0-6ubuntu2~24.04.1) 13.3.0

### install the requirements

```cmd
sudo apt update
```

```cmd
sudo apt install cmake build-essential libboost-all-dev libprotobuf-dev protobuf-compiler libmuduo-dev
```

## compile the project

```cmd
cd KVstorageBaseRaft-cpp
```

```cmd
mkdir build && cd build
```

```cmd
cmake ..
```

```cmd
make -j$(nproc)
```

when the compile is error, please check the requirements. Then delete the build directory and recompile.

```cmd
cd build
```

```cmd
rm -rf *
```

## run the project

```cmd
cd ../bin
```

Run the core of Raft algorithm,this will start 3 nodes:

```cmd
./raftCoreRun -n 3 -f test.conf   
```

Run the client:

```cmd
./callerMain
```

## Test the performance of the database

we use the perf tool to test the performance of the database. First, we need to install the perf tool.

```cmd
sudo apt install linux-tools-generic linux-tools-6.8.0-138-generic
```

```cmd
sudo ln -sf /usr/lib/linux-tools/6.8.0-138-generic/perf /usr/local/bin/perf
```

```cmd
sudo git clone https://github.com/brendangregg/FlameGraph.git /opt/FlameGraph
```

Then we can use the perf tool to test the performance of the database.

```cmd
sudo bash /mnt/d/project/cache/KVstorageBaseRaft-cpp/bench/perf_raft.sh
```

```cmd
bash /mnt/d/project/cache/KVstorageBaseRaft-cpp/bench/show_hotspots.sh
```

## The version of rocksdb

We use the rocksdb to store the data. The version of rocksdb is 8.9.1-2.

```cmd
 dpkg -l | grep rocksdb
```

ii  librocksdb-dev                         8.9.1-2                                 amd64        persistent Key-Value Store for Flash and RAM Storage (development)
ii  librocksdb8.9                          8.9.1-2                                 amd64        persistent Key-Value Store for Flash and RAM Storage
