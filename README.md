# Minimalist Hadoop and HBase Local Cluster Setup

A lightweight, single-node Hadoop (v3.5) and HBase (v2.6) development cluster fully containerized with Docker Compose. It operates natively in host networking mode for maximum throughput and includes bespoke shell dashboards for live health and storage monitoring.

## Key Features:
- Production-Like Stack: Configured for NameNode, DataNode, ZooKeeper, HBase Master, and RegionServer.
- Live Custom Dashboards: Includes lightweight bash utilities (compose-watch.sh and storage-watch.sh) utilizing native ANSI formatting to track container status and cluster metrics in real-time.
- Host Networking Mode: Zero-bridge overhead for fast internal RPC and external UI access.
