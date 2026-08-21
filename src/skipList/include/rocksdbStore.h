//
// RocksDB 适配层
// 提供与 SkipList 相同的接口,实现存储引擎的平滑替换
// 优势:持久化、支持大数据量、支持范围查询
//
#ifndef ROCKSDB_STORE_H
#define ROCKSDB_STORE_H

#include <iostream>
#include <mutex>
#include <rocksdb/db.h>
#include <rocksdb/options.h>
#include <rocksdb/slice.h>
#include <rocksdb/table.h>
#include <rocksdb/filter_policy.h>
#include <string>
#include <unistd.h>  // getpid

template <typename K, typename V>
class RocksdbStore {
 public:
  // max_level_unused 仅为兼容 SkipList 接口保留
  // nodeId 用于区分不同 raft 节点的 db 路径(通过外部调用 setNodeId)
  explicit RocksdbStore(int max_level_unused = 0) {
    // 默认用 pid 区分,后续可通过 setNodeId 设置更友好的路径
    m_dbPath = "/tmp/raft_kv_pid" + std::to_string(getpid()) + ".rocksdb";

    rocksdb::Options options;
    options.create_if_missing = true;
    // 优化:开启 bloom filter 加速 point lookup
    rocksdb::BlockBasedTableOptions table_options;
    table_options.filter_policy.reset(rocksdb::NewBloomFilterPolicy(10, false));
    options.table_factory.reset(rocksdb::NewBlockBasedTableFactory(table_options));

    rocksdb::DB* db = nullptr;
    rocksdb::Status s = rocksdb::DB::Open(options, m_dbPath, &db);
    if (!s.ok()) {
      std::cerr << "[RocksdbStore] Open failed: " << s.ToString()
                << ", path=" << m_dbPath << std::endl;
      m_db = nullptr;
      return;
    }
    m_db = std::shared_ptr<rocksdb::DB>(db);
    std::cout << "[RocksdbStore] Open db: " << m_dbPath << " success" << std::endl;
  }

  ~RocksdbStore() {
    // shared_ptr 会自动关闭 db
  }

  // 与 SkipList::insert_set_element 接口一致:存在则更新,不存在则插入
  void insert_set_element(K& key, V& value) {
    if (!m_db) return;
    std::lock_guard<std::mutex> lg(m_mtx);
    rocksdb::WriteOptions wopts;
    rocksdb::Status s = m_db->Put(wopts, rocksdb::Slice(key), rocksdb::Slice(value));
    if (!s.ok()) {
      std::cerr << "[RocksdbStore] Put failed: " << s.ToString() << std::endl;
    }
  }

  // 与 SkipList::search_element 接口一致:查找 key,找到则把值写入 value 并返回 true
  bool search_element(K key, V& value) {
    if (!m_db) return false;
    std::lock_guard<std::mutex> lg(m_mtx);
    rocksdb::ReadOptions ropts;
    std::string val;
    rocksdb::Status s = m_db->Get(ropts, rocksdb::Slice(key), &val);
    if (s.ok()) {
      value = val;
      return true;
    }
    return false;
  }

  // 与 SkipList::dump_file 接口一致:导出全量数据用于快照
  // 注意:RocksDB 本身已持久化,这里返回空字符串即可,快照由 RocksDB 自身管理
  // 但为了与现有 raft 快照机制兼容,仍导出全量数据
  std::string dump_file() {
    if (!m_db) return "";
    std::lock_guard<std::mutex> lg(m_mtx);
    std::string result;
    rocksdb::ReadOptions ropts;
    rocksdb::Iterator* it = m_db->NewIterator(ropts);
    // 格式:key1\x01value1\x02key2\x01value2\x02...
    // 使用非可见字符避免与数据内容冲突
    const char SEP = '\x01';
    const char END = '\x02';
    for (it->SeekToFirst(); it->Valid(); it->Next()) {
      result += it->key().ToString();
      result += SEP;
      result += it->value().ToString();
      result += END;
    }
    delete it;
    return result;
  }

  // 与 SkipList::load_file 接口一致:从快照字符串恢复数据
  void load_file(const std::string& dumpStr) {
    if (!m_db || dumpStr.empty()) return;
    std::lock_guard<std::mutex> lg(m_mtx);
    rocksdb::WriteBatch batch;
    const char SEP = '\x01';
    const char END = '\x02';
    size_t pos = 0;
    while (pos < dumpStr.size()) {
      size_t sepPos = dumpStr.find(SEP, pos);
      if (sepPos == std::string::npos) break;
      size_t endPos = dumpStr.find(END, sepPos + 1);
      if (endPos == std::string::npos) break;
      std::string key = dumpStr.substr(pos, sepPos - pos);
      std::string val = dumpStr.substr(sepPos + 1, endPos - sepPos - 1);
      batch.Put(rocksdb::Slice(key), rocksdb::Slice(val));
      pos = endPos + 1;
    }
    rocksdb::WriteOptions wopts;
    m_db->Write(wopts, &batch);
  }

  // 兼容 SkipList 的 display_list 接口
  void display_list() {
    if (!m_db) return;
    std::lock_guard<std::mutex> lg(m_mtx);
    std::cout << "\n*****RocksDB*****\n";
    rocksdb::ReadOptions ropts;
    rocksdb::Iterator* it = m_db->NewIterator(ropts);
    for (it->SeekToFirst(); it->Valid(); it->Next()) {
      std::cout << it->key().ToString() << ":" << it->value().ToString() << ";";
    }
    std::cout << std::endl;
    delete it;
  }

  int size() {
    if (!m_db) return 0;
    std::lock_guard<std::mutex> lg(m_mtx);
    int count = 0;
    rocksdb::ReadOptions ropts;
    rocksdb::Iterator* it = m_db->NewIterator(ropts);
    for (it->SeekToFirst(); it->Valid(); it->Next()) count++;
    delete it;
    return count;
  }

 private:
  std::shared_ptr<rocksdb::DB> m_db;
  std::string m_dbPath;
  std::mutex m_mtx;
};

#endif  // ROCKSDB_STORE_H
