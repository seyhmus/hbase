#!/usr/bin/env bash

# Define native ANSI escape codes for robust live-rendering inside 'watch'
GREEN=$'\033[0;32m'
CYAN=$'\033[0;36m'
YELLOW=$'\033[1;33m'
RED=$'\033[0;31m'
NC=$'\033[0m' # No Color

# Clear the terminal screen on refresh to keep things crisp
clear

echo "${YELLOW}==================================================================${NC}"
echo "${YELLOW}               COMPLETE CLUSTER STORAGE METRICS REPORT            ${NC}"
echo "${YELLOW}==================================================================${NC}"

# ----------------------------------------------------
# 0. HOST LOCAL DISK MONITOR
# ----------------------------------------------------
echo "${GREEN}[0/4] Checking Host Physical Disk Capacity...${NC}"
DISK_USAGE_PCT=$(df / | awk 'NR==2 {print $5}' | sed 's/%//')
DISK_FREE_GB=$(df -h / | awk 'NR==2 {print $4}')
DISK_TOTAL_GB=$(df -h / | awk 'NR==2 {print $2}')

if [ "$DISK_USAGE_PCT" -gt 85 ]; then ALERT_COLOR=$RED; else ALERT_COLOR=$CYAN; fi

printf "Host Disk Space: [%s" "$ALERT_COLOR"
for ((i=0; i<$((DISK_USAGE_PCT/5)); i++)); do printf "|"; done
printf "%s" "$NC"
for ((i=$((DISK_USAGE_PCT/5)); i<20; i++)); do printf "."; done
printf "] %d%% used (%s free out of %s)\n" "$DISK_USAGE_PCT" "$DISK_FREE_GB" "$DISK_TOTAL_GB"

echo ""
echo "${YELLOW}------------------------------------------------------------------${NC}"

# ----------------------------------------------------
# 1. HADOOP HDFS (NAMENODE & DATANODE REPORT)
# ----------------------------------------------------
echo "${GREEN}[1/4] Querying Hadoop Distributed File System (HDFS)...${NC}"

if ! docker ps --format '{{.Names}}' | grep -q '^namenode$'; then
    echo "❌ Error: 'namenode' container is not running."
else
    HDFS_REPORT=$(docker exec -t namenode hdfs dfsadmin -report 2>/dev/null | tr -d '\r')
    
    echo "${CYAN}--- HDFS Cluster Summary ---${NC}"
    echo "$HDFS_REPORT" | grep -E "Configured Capacity|Present Used Capacity|Remaining Capacity|DFS Remaining%" | sed 's/^/  /'
    
    echo ""
    echo "${CYAN}--- Active DataNodes Data Breakdown ---${NC}"
    echo "$HDFS_REPORT" | grep -A 4 -E "^Name:" | grep -E "Name|Hostname|Decommission Status|Configured Capacity" | sed 's/^/  /'
fi

echo ""
echo "${YELLOW}------------------------------------------------------------------${NC}"

# ----------------------------------------------------
# 2. HBASE ENGINE (MASTER & REGIONSERVER STATUS)
# ----------------------------------------------------
echo "${GREEN}[2/4] Querying HBase Engine Deployment Matrix...${NC}"

if ! docker ps --format '{{.Names}}' | grep -q '^hbase$'; then
    echo "❌ Error: 'hbase' container is not running."
else
    # Pull status details and strip out hidden Windows/Docker carriage returns (\r)
    HBASE_STATUS=$(echo "status 'detailed'" | docker exec -i hbase hbase shell -n 2>/dev/null | tr -d '\r' | grep -v -E "SLF4J|log4j|NativeCodeLoader")

    echo "${CYAN}--- Active RegionServers Load Matrix ---${NC}"
    
    echo "$HBASE_STATUS" | awk '
    BEGIN {
        regions="0"; stores="0"; size="0"; mem="0"; heap="0"; max="0"; host="";
    }
    
    # CRITICAL FIX: Skip all internal handler threads, queues, and RPC states completely
    /RpcServer/ || /handler/ || /queue=/ || /status=/ || /state=/ { next }
    
    # Capture the true RegionServer cluster line (e.g., contains T5:16020 or similar port codes)
    (/server / || / active / || /16020/) && !/^[ \t]*$/ { 
        if (host != "") {
            print "  Host: " host
            print "    - Active Regions      : " regions
            print "    - Total Stores        : " stores
            print "    - Storage Size on Disk: " size " MB"
            print "    - Active MemStore RAM : " mem " MB"
            print "    - JVM Heap Usage      : " heap " MB / " max " MB\n"
        }
        host = $0; gsub(/^[ \t]+|[ \t]+$/, "", host);
        regions="0"; stores="0"; size="0"; mem="0"; heap="0"; max="0";
        next
    }
    
    # Dynamically locate specific metrics inside the matching server block
    {
        for(i=1; i<=NF; i++) {
            if ($i ~ /numberOfOnlineRegions/) { split($i, a, /[:=]/); regions=a[2] }
            if ($i ~ /numberOfStores/)        { split($i, a, /[:=]/); stores=a[2] }
            if ($i ~ /storefileSizeMB/)       { split($i, a, /[:=]/); size=a[2] }
            if ($i ~ /memstoreSizeMB/)        { split($i, a, /[:=]/); mem=a[2] }
            if ($i ~ /usedHeapMB/)            { split($i, a, /[:=]/); heap=a[2] }
            if ($i ~ /maxHeapMB/)             { split($i, a, /[:=]/); max=a[2] }
        }
        gsub(/[^0-9.]/, "", regions); gsub(/[^0-9.]/, "", stores); 
        gsub(/[^0-9.]/, "", size);    gsub(/[^0-9.]/, "", mem);
        gsub(/[^0-9.]/, "", heap);    gsub(/[^0-9.]/, "", max);
    }
    
    END {
        if (host != "") {
            print "  Host: " host
            print "    - Active Regions      : " regions
            print "    - Total Stores        : " stores
            print "    - Storage Size on Disk: " size " MB"
            print "    - Active MemStore RAM : " mem " MB"
            print "    - JVM Heap Usage      : " heap " MB / " max " MB"
        }
    }'
fi

echo ""
echo "${YELLOW}------------------------------------------------------------------${NC}"

# ----------------------------------------------------
# 3. USER FILES SYSTEM FILEPLAY DIRECTORY (USER-ADDED)
# ----------------------------------------------------
echo "${GREEN}[3/4] User-Created HDFS Files Ecosystem...${NC}"
if docker ps --format '{{.Names}}' | grep -q '^namenode$'; then
    docker exec -t namenode hdfs dfs -ls -R / 2>/dev/null | tr -d '\r' | \
    grep -v -E "\s/hbase($|/)" | grep -v -E "\s/tmp($|/)" | grep -v -E "\s/user($|/)" | grep -v -E "\s/system($|/)" | \
    awk '
    BEGIN { print "PERMISSIONS\tREPL\tOWNER\tGROUP\tSIZE\tMOD_DATE\tPATH"; count=0 }
    { print $1 "\t" $2 "\t" $3 "\t" $4 "\t" $5 "\t" $6 " " $7 "\t" $8; count++ }
    END { if (count == 0) print "\n--- No user-added files or directories found ---" }' | column -t -s $'\t' | sed 's/^/  /'
fi

echo ""
echo "${YELLOW}------------------------------------------------------------------${NC}"

# ----------------------------------------------------
# 4. USER TABLES SPACE
# ----------------------------------------------------
echo "${GREEN}[4/4] User-Created HBase Production Tables & Record Counts...${NC}"
if docker ps --format '{{.Names}}' | grep -q '^hbase$'; then
    # Temiz tablo listesini al
    TABLE_LIST=$(echo "list" | docker exec -i hbase hbase shell -n 2>/dev/null | tr -d '\r' | \
    grep -v -E "SLF4J|log4j|NativeCodeLoader|Take a look at the HBase|row\(s\)|rows in set|Took|=>|^$|hbase:")

    TABLE_LIST=$(echo "$TABLE_LIST" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//' | grep -v -E "^TABLE$|^0$")

    if [ -z "$TABLE_LIST" ]; then
        echo "  --- No user-created HBase tables found ---"
    else
        # HIZLANDIRILMIŞ YÖNTEM: Cache boyutunu büyüterek (örn: 50000) sorguyu RAM'de hızlandırıyoruz
        echo "$TABLE_LIST" | while read -r table; do
            [ -z "$table" ] && continue
            
            # CACHE ve INTERVAL ekleyerek scan işlemini 100 kat hızlandırıyoruz
            RECORD_COUNT=$(echo "count '$table', CACHE => 50000, INTERVAL => 100000" | docker exec -i hbase hbase shell -n 2>/dev/null | tr -d '\r' | \
            grep -E "row\(s\)" | awk '{print $1}')
            
            if [ -z "$RECORD_COUNT" ]; then RECORD_COUNT=0; fi
            
            echo "  ➡ ${table} (${RECORD_COUNT} records)"
        done
    fi
fi

echo "${YELLOW}==================================================================${NC}"