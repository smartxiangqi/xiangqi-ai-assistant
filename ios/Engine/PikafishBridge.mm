#include "PikafishBridge.h"

#include <condition_variable>
#include <cstdlib>
#include <chrono>
#include <cstring>
#include <deque>
#include <filesystem>
#include <memory>
#include <sstream>
#include <mutex>
#include <new>
#include <streambuf>
#include <string>
#include <thread>
#include <utility>
#include <vector>

#include "attacks.h"
#include "position.h"
#include "tune.h"
#include "uci.h"

namespace {

class LineQueue {
public:
    void push(std::string value) {
        {
            std::lock_guard<std::mutex> lock(mutex_);
            if (closed_) return;
            lines_.push_back(std::move(value));
        }
        ready_.notify_one();
    }

    bool pop(std::string &value, int timeoutMs) {
        std::unique_lock<std::mutex> lock(mutex_);
        if (!ready_.wait_for(lock, std::chrono::milliseconds(timeoutMs),
                             [&] { return closed_ || !lines_.empty(); })) {
            return false;
        }
        if (lines_.empty()) return false;
        value = std::move(lines_.front());
        lines_.pop_front();
        return true;
    }

    void close() {
        {
            std::lock_guard<std::mutex> lock(mutex_);
            closed_ = true;
        }
        ready_.notify_all();
    }

private:
    std::mutex mutex_;
    std::condition_variable ready_;
    std::deque<std::string> lines_;
    bool closed_ = false;
};

class QueueInputBuffer final : public std::streambuf {
public:
    explicit QueueInputBuffer(LineQueue &queue) : queue_(queue) {}

protected:
    int_type underflow() override {
        if (gptr() && gptr() < egptr()) return traits_type::to_int_type(*gptr());
        if (!queue_.pop(line_, 24 * 60 * 60 * 1000)) return traits_type::eof();
        line_.push_back('\n');
        setg(line_.data(), line_.data(), line_.data() + line_.size());
        return traits_type::to_int_type(*gptr());
    }

private:
    LineQueue &queue_;
    std::string line_;
};

class QueueOutputBuffer final : public std::streambuf {
public:
    explicit QueueOutputBuffer(LineQueue &queue) : queue_(queue) {}

protected:
    int_type overflow(int_type ch) override {
        if (traits_type::eq_int_type(ch, traits_type::eof())) {
            flushLine();
            return traits_type::not_eof(ch);
        }
        const char value = traits_type::to_char_type(ch);
        if (value == '\n') flushLine();
        else pending_.push_back(value);
        return ch;
    }

    int sync() override {
        flushLine();
        return 0;
    }

private:
    void flushLine() {
        if (!pending_.empty()) {
            queue_.push(std::move(pending_));
            pending_.clear();
        }
    }

    LineQueue &queue_;
    std::string pending_;
};

struct EngineBridge {
    LineQueue input;
    LineQueue output;
    std::string networkPath;
    std::thread worker;
    bool started = false;

    explicit EngineBridge(const std::string &path) : networkPath(path) {
        worker = std::thread([this] { run(); });
        started = true;
    }

    void run() {
        QueueInputBuffer inputBuffer(input);
        QueueOutputBuffer outputBuffer(output);
        auto *oldInput = std::cin.rdbuf(&inputBuffer);
        auto *oldOutput = std::cout.rdbuf(&outputBuffer);

        try {
            Stockfish::Attacks::init();
            Stockfish::Position::init();

            // argv[0] is used to resolve Pikafish's binary directory. Configure
            // EvalFile explicitly instead of relying on a bundled default name.
            const std::string executablePath = "/Applications/XiangqiAssistant.app/XiangqiAssistant";
            std::vector<char> executable(executablePath.begin(), executablePath.end());
            executable.push_back(0);
            char *arguments[] = {executable.data(), nullptr};
            Stockfish::CommandLine commandLine(1, arguments);
            Stockfish::UCIEngine engine(std::move(commandLine));
            Stockfish::Tune::init(engine.engine_options());
            std::istringstream networkOption("name EvalFile value " + networkPath);
            engine.engine_options().setoption(networkOption);
            engine.loop();
        } catch (const std::exception &error) {
            output.push(std::string("info string native bridge exception: ") + error.what());
        } catch (...) {
            output.push("info string native bridge unknown exception");
        }

        std::cout.rdbuf(oldOutput);
        std::cin.rdbuf(oldInput);
        output.close();
    }

    ~EngineBridge() {
        input.push("quit");
        input.close();
        if (worker.joinable()) worker.join();
    }
};

} // namespace

extern "C" PikaEngineHandle pika_engine_create(const char *network_path) {
    if (!network_path || network_path[0] == '\0') return nullptr;
    try {
        const std::filesystem::path path(network_path);
        if (!std::filesystem::exists(path) || !std::filesystem::is_regular_file(path)) return nullptr;
        return new EngineBridge(path.string());
    } catch (...) {
        return nullptr;
    }
}

extern "C" int32_t pika_engine_write_line(PikaEngineHandle handle, const char *line) {
    if (!handle || !line) return 0;
    static_cast<EngineBridge *>(handle)->input.push(line);
    return 1;
}

extern "C" char *pika_engine_read_line(PikaEngineHandle handle, int32_t timeout_ms) {
    if (!handle) return nullptr;
    std::string line;
    if (!static_cast<EngineBridge *>(handle)->output.pop(line, timeout_ms)) return nullptr;
    char *copy = static_cast<char *>(std::malloc(line.size() + 1));
    if (!copy) return nullptr;
    std::memcpy(copy, line.c_str(), line.size() + 1);
    return copy;
}

extern "C" void pika_engine_free_string(char *line) {
    std::free(line);
}

extern "C" void pika_engine_destroy(PikaEngineHandle handle) {
    delete static_cast<EngineBridge *>(handle);
}
