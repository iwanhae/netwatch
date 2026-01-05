#include "vmlinux.h"
#include <bpf/bpf_helpers.h>
#include <bpf/bpf_tracing.h>
#include <bpf/bpf_core_read.h>

#include "netwatch.h"

struct {
    __uint(type, BPF_MAP_TYPE_HASH);
    __uint(max_entries, MAX_ENTRIES);
    __type(key, struct traffic_key);
    __type(value, struct traffic_value);
} traffic_map SEC(".maps");

static __always_inline void update_tx(__u64 len)
{
    struct traffic_key key = {};
    struct traffic_value *val, new_val = {};
    __u32 pid = bpf_get_current_pid_tgid() >> 32;

    if (pid == 0 || len == 0)
        return;

    key.pid = pid;
    bpf_get_current_comm(&key.comm, sizeof(key.comm));
    key.ifindex = 0;

    val = bpf_map_lookup_elem(&traffic_map, &key);
    if (val) {
        __sync_fetch_and_add(&val->bytes, len);
        __sync_fetch_and_add(&val->packets, 1);
        __sync_fetch_and_add(&val->tx_bytes, len);
        __sync_fetch_and_add(&val->tx_packets, 1);
    } else {
        __builtin_memset(&new_val, 0, sizeof(new_val));
        new_val.bytes = len;
        new_val.packets = 1;
        new_val.tx_bytes = len;
        new_val.tx_packets = 1;
        bpf_map_update_elem(&traffic_map, &key, &new_val, BPF_ANY);
    }
}

static __always_inline void update_rx(__u64 len)
{
    struct traffic_key key = {};
    struct traffic_value *val, new_val = {};
    __u32 pid = bpf_get_current_pid_tgid() >> 32;

    if (pid == 0 || len == 0)
        return;

    key.pid = pid;
    bpf_get_current_comm(&key.comm, sizeof(key.comm));
    key.ifindex = 0;

    val = bpf_map_lookup_elem(&traffic_map, &key);
    if (val) {
        __sync_fetch_and_add(&val->bytes, len);
        __sync_fetch_and_add(&val->packets, 1);
        __sync_fetch_and_add(&val->rx_bytes, len);
        __sync_fetch_and_add(&val->rx_packets, 1);
    } else {
        __builtin_memset(&new_val, 0, sizeof(new_val));
        new_val.bytes = len;
        new_val.packets = 1;
        new_val.rx_bytes = len;
        new_val.rx_packets = 1;
        bpf_map_update_elem(&traffic_map, &key, &new_val, BPF_ANY);
    }
}

SEC("kretprobe/sock_sendmsg")
int kretprobe_sock_sendmsg(struct pt_regs *ctx)
{
    int ret = PT_REGS_RC(ctx);

    if (ret <= 0)
        return 0;

    update_tx(ret);

    return 0;
}

SEC("kretprobe/sock_recvmsg")
int kretprobe_sock_recvmsg(struct pt_regs *ctx)
{
    int ret = PT_REGS_RC(ctx);

    if (ret <= 0)
        return 0;

    update_rx(ret);

    return 0;
}

SEC("kretprobe/__x64_sys_sendfile")
int kretprobe_sys_sendfile(struct pt_regs *ctx)
{
    ssize_t ret = PT_REGS_RC(ctx);

    if (ret <= 0)
        return 0;

    update_tx(ret);

    return 0;
}

SEC("kretprobe/__x64_sys_sendfile64")
int kretprobe_sys_sendfile64(struct pt_regs *ctx)
{
    ssize_t ret = PT_REGS_RC(ctx);

    if (ret <= 0)
        return 0;

    update_tx(ret);

    return 0;
}

SEC("kretprobe/do_sendfile")
int kretprobe_do_sendfile(struct pt_regs *ctx)
{
    ssize_t ret = PT_REGS_RC(ctx);

    if (ret <= 0)
        return 0;

    update_tx(ret);

    return 0;
}

SEC("kretprobe/__x64_sys_splice")
int kretprobe_sys_splice(struct pt_regs *ctx)
{
    ssize_t ret = PT_REGS_RC(ctx);

    if (ret <= 0)
        return 0;

    update_tx(ret);

    return 0;
}

SEC("kretprobe/__x64_sys_vmsplice")
int kretprobe_sys_vmsplice(struct pt_regs *ctx)
{
    ssize_t ret = PT_REGS_RC(ctx);

    if (ret <= 0)
        return 0;

    update_tx(ret);

    return 0;
}

SEC("kretprobe/__x64_sys_writev")
int kretprobe_sys_writev(struct pt_regs *ctx)
{
    ssize_t ret = PT_REGS_RC(ctx);

    if (ret <= 0)
        return 0;

    update_tx(ret);

    return 0;
}

SEC("kretprobe/__x64_sys_write")
int kretprobe_sys_write(struct pt_regs *ctx)
{
    ssize_t ret = PT_REGS_RC(ctx);

    if (ret <= 0)
        return 0;

    update_tx(ret);

    return 0;
}

SEC("kretprobe/__x64_sys_sendto")
int kretprobe_sys_sendto(struct pt_regs *ctx)
{
    ssize_t ret = PT_REGS_RC(ctx);

    if (ret <= 0)
        return 0;

    update_tx(ret);

    return 0;
}

SEC("kretprobe/__x64_sys_sendmsg")
int kretprobe_sys_sendmsg(struct pt_regs *ctx)
{
    ssize_t ret = PT_REGS_RC(ctx);

    if (ret <= 0)
        return 0;

    update_tx(ret);

    return 0;
}

char _license[] SEC("license") = "GPL";
