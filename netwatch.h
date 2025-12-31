#ifndef __NETWATCH_H__
#define __NETWATCH_H__

#define MAX_COMM 16
#define MAX_ENTRIES 1024

struct traffic_key {
    __u32 pid;
    __u32 ifindex;
    char comm[MAX_COMM];
};

struct traffic_value {
    __u64 bytes;
    __u64 packets;
    __u64 tx_bytes;
    __u64 rx_bytes;
    __u64 tx_packets;
    __u64 rx_packets;
};

#endif
