#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <errno.h>
#include <signal.h>
#include <time.h>
#include <sys/resource.h>
#include <bpf/bpf.h>
#include <bpf/libbpf.h>
#include "netwatch.h"

static volatile bool exiting = false;

static void sig_handler(int sig)
{
    exiting = true;
}

static void print_stats(struct traffic_key *key, struct traffic_value *val,
                       struct traffic_value *prev_val, double elapsed_time)
{
    double tx_mbps, rx_mbps, total_mbps;

    tx_mbps = (val->tx_bytes - prev_val->tx_bytes) * 8.0 / (elapsed_time * 1000000.0);
    rx_mbps = (val->rx_bytes - prev_val->rx_bytes) * 8.0 / (elapsed_time * 1000000.0);
    total_mbps = tx_mbps + rx_mbps;

    printf("%-7d %-16s %12.2f %12.2f %12.2f %12llu %12llu\n",
           key->pid, key->comm,
           tx_mbps, rx_mbps, total_mbps,
           (unsigned long long)val->tx_bytes, (unsigned long long)val->rx_bytes);
}

int main(int argc, char **argv)
{
    struct bpf_object *obj;
    struct bpf_program *prog_send, *prog_recv;
    struct bpf_program *prog_sendfile64, *prog_sendfile;
    struct bpf_program *prog_splice64, *prog_vmsplice64;
    struct bpf_map *map;
    struct bpf_link *link_send, *link_recv;
    struct bpf_link *link_sendfile64, *link_sendfile;
    struct bpf_link *link_splice64, *link_vmsplice64;
    int map_fd;
    struct sigaction sa = {};
    struct rlimit rlim = {RLIM_INFINITY, RLIM_INFINITY};
    struct traffic_key prev_keys[MAX_ENTRIES];
    struct traffic_value prev_vals[MAX_ENTRIES];
    int key_count = 0;
    struct timespec ts_start, ts_end;
    double elapsed_time;

    // Disable output buffering for testing
    setvbuf(stdout, NULL, _IONBF, 0);
    setvbuf(stderr, NULL, _IONBF, 0);

    if (argc != 1) {
        fprintf(stderr, "Usage: %s\n", argv[0]);
        return 1;
    }

    if (setrlimit(RLIMIT_MEMLOCK, &rlim)) {
        perror("setrlimit");
        return 1;
    }

    sa.sa_handler = sig_handler;
    sigaction(SIGINT, &sa, NULL);
    sigaction(SIGTERM, &sa, NULL);

    printf("Loading eBPF program...\n");

    obj = bpf_object__open_file("netwatch_kern.o", NULL);
    if (libbpf_get_error(obj)) {
        fprintf(stderr, "Failed to open eBPF object\n");
        return 1;
    }

    if (bpf_object__load(obj)) {
        fprintf(stderr, "Failed to load eBPF object\n");
        bpf_object__close(obj);
        return 1;
    }

    struct bpf_program *prog_do_sendfile = NULL;
    struct bpf_link *link_do_sendfile = NULL;

    prog_send = bpf_object__find_program_by_name(obj, "kprobe_sock_sendmsg");
    prog_recv = bpf_object__find_program_by_name(obj, "kretprobe_sock_recvmsg");
    prog_sendfile = bpf_object__find_program_by_name(obj, "kretprobe___x64_sys_sendfile");
    prog_sendfile64 = bpf_object__find_program_by_name(obj, "kretprobe___x64_sys_sendfile64");
    prog_do_sendfile = bpf_object__find_program_by_name(obj, "kretprobe_do_sendfile");
    prog_splice64 = bpf_object__find_program_by_name(obj, "kretprobe___x64_sys_splice");
    prog_vmsplice64 = bpf_object__find_program_by_name(obj, "kretprobe___x64_sys_vmsplice");

    if (!prog_send || !prog_recv) {
        fprintf(stderr, "Failed to find eBPF programs\n");
        bpf_object__close(obj);
        return 1;
    }

    map = bpf_object__find_map_by_name(obj, "traffic_map");
    if (!map) {
        fprintf(stderr, "Failed to find traffic map\n");
        bpf_object__close(obj);
        return 1;
    }

    map_fd = bpf_map__fd(map);

    printf("Attaching kprobes...\n");

    link_send = bpf_program__attach_kprobe(prog_send, false, "sock_sendmsg");
    if (libbpf_get_error(link_send)) {
        fprintf(stderr, "Failed to attach kprobe to sock_sendmsg\n");
        bpf_object__close(obj);
        return 1;
    }

    link_recv = bpf_program__attach_kprobe(prog_recv, true, "sock_recvmsg");
    if (libbpf_get_error(link_recv)) {
        fprintf(stderr, "Failed to attach kretprobe to sock_recvmsg\n");
        bpf_link__destroy(link_send);
        bpf_object__close(obj);
        return 1;
    }

    if (prog_sendfile64) {
        link_sendfile64 = bpf_program__attach(prog_sendfile64);
        if (libbpf_get_error(link_sendfile64)) {
            printf("Warning: Could not attach to __x64_sys_sendfile\n");
            link_sendfile64 = NULL;
        }
    } else {
        link_sendfile64 = NULL;
    }

    if (prog_sendfile) {
        link_sendfile = bpf_program__attach(prog_sendfile);
        if (libbpf_get_error(link_sendfile)) {
            printf("Warning: Could not attach to __x64_sys_sendfile\n");
            link_sendfile = NULL;
        }
    } else {
        link_sendfile = NULL;
    }

    if (prog_do_sendfile) {
        link_do_sendfile = bpf_program__attach(prog_do_sendfile);
        if (libbpf_get_error(link_do_sendfile)) {
            printf("Warning: Could not attach to do_sendfile\n");
            link_do_sendfile = NULL;
        }
    } else {
        link_do_sendfile = NULL;
    }

    if (prog_splice64) {
        link_splice64 = bpf_program__attach(prog_splice64);
        if (libbpf_get_error(link_splice64)) {
            printf("Warning: Could not attach to __x64_sys_splice\n");
            link_splice64 = NULL;
        }
    } else {
        link_splice64 = NULL;
    }

    if (prog_vmsplice64) {
        link_vmsplice64 = bpf_program__attach(prog_vmsplice64);
        if (libbpf_get_error(link_vmsplice64)) {
            printf("Warning: Could not attach to __x64_sys_vmsplice\n");
            link_vmsplice64 = NULL;
        }
    } else {
        link_vmsplice64 = NULL;
    }

    printf("Kprobes attached successfully\n\n");
    printf("Monitoring network traffic...\n");
    printf("Press Ctrl+C to stop\n\n");
    printf("%-7s %-16s %12s %12s %12s %12s %12s\n",
           "PID", "COMM", "TX (Mbps)", "RX (Mbps)", "TOTAL (Mbps)",
           "TX BYTES", "RX BYTES");
    printf("-------- ---------------- ------------ ------------ ------------ ------------ ------------\n");

    clock_gettime(CLOCK_MONOTONIC, &ts_start);

    while (!exiting) {
        sleep(1);

        clock_gettime(CLOCK_MONOTONIC, &ts_end);
        elapsed_time = (ts_end.tv_sec - ts_start.tv_sec) +
                      (ts_end.tv_nsec - ts_start.tv_nsec) / 1000000000.0;
        ts_start = ts_end;

        printf("\033[H\033[J");
        printf("%-7s %-16s %12s %12s %12s %12s %12s\n",
               "PID", "COMM", "TX (Mbps)", "RX (Mbps)", "TOTAL (Mbps)",
               "TX BYTES", "RX BYTES");
        printf("-------- ---------------- ------------ ------------ ------------ ------------ ------------\n");

        struct traffic_key keys[MAX_ENTRIES];
        struct traffic_value vals[MAX_ENTRIES];
        int count = 0;

        for (int i = 0; i < MAX_ENTRIES; i++) {
            if (bpf_map_get_next_key(map_fd,
                                     i == 0 ? NULL : &keys[i-1],
                                     &keys[i]) == 0) {
                if (bpf_map_lookup_elem(map_fd, &keys[i], &vals[i]) == 0) {
                    count++;
                }
            } else {
                break;
            }
        }

        for (int i = 0; i < count; i++) {
            struct traffic_value *prev_val = NULL;

            for (int j = 0; j < key_count; j++) {
                if (prev_keys[j].pid == keys[i].pid) {
                    prev_val = &prev_vals[j];
                    break;
                }
            }

            if (prev_val) {
                print_stats(&keys[i], &vals[i], prev_val, elapsed_time);
            } else {
                print_stats(&keys[i], &vals[i], &vals[i], elapsed_time);
            }

            prev_keys[i] = keys[i];
            prev_vals[i] = vals[i];
        }
        key_count = count;
    }

    printf("\n\nCleaning up...\n");

    bpf_link__destroy(link_send);
    bpf_link__destroy(link_recv);
    if (link_sendfile64)
        bpf_link__destroy(link_sendfile64);
    if (link_sendfile)
        bpf_link__destroy(link_sendfile);
    if (link_do_sendfile)
        bpf_link__destroy(link_do_sendfile);
    if (link_splice64)
        bpf_link__destroy(link_splice64);
    if (link_vmsplice64)
        bpf_link__destroy(link_vmsplice64);
    bpf_object__close(obj);

    printf("Done!\n");

    return 0;
}
