#!/bin/bash

# 加速器域名配置
CONFIG="${HOME}/.docker-registry"

CONFIG_INFO="配置文件缺失
    ❌ 错误: 未配置 MIRROR_BASE。
    请在环境变量中设置，或创建文件 ${CONFIG_FILE} 并在其中写入： MRROR_BASE="example.com"
    MRROR_BASE只用设置docker.io加速域名即可，其他镜像源会自动替换对应的地址
    注意：目前只支持轩辕镜像，非付费用户只支持docker.io拉取.
"

# 判断是否配置了加速镜像地址
if [ -z "${MIRROR_BASE}" ];then
    if [ -f "${CONFIG}" ];then
        key=$(head -n 1 "${CONFIG}" | awk -F"=" '{print $1}')
        value=$(head -n 1 "${CONFIG}" | awk -F"=" '{print $2}' | tr -d '"')
        
        if [[ "${key}" == "MIRROR_BASE" && -n "${value}" ]]; then
            MIRROR_BASE="${value}"
        else
            echo "$CONFIG_INFO"
            exit 1
        fi
    fi
fi


# 检查是否传入了镜像参数
if [ -z "$1" ]; then
    echo "用法: docker-pull <镜像地址>"
    echo "示例: docker-pull mysql:3.1.1"
    echo "示例: docker-pull ghcr.io/open-telemetry/opentelemetry-collector-contrib:0.166.0"
    exit 1
fi

ORIGINAL_IMAGE=$1
MIRROR_IMAGE=""
REGISTRY_TYPE="dockerhub" # 默认假设是 docker hub

# 1. 判断镜像仓库类型
# 如果第一个 '/' 前面包含 '.' 或者 ':'，说明带有自定义域名（比如 ghcr.io, quay.io, registry.k8s.io）
if [[ "$ORIGINAL_IMAGE" == *"/"* && ( "${ORIGINAL_IMAGE%%/*}" == *.* || "${ORIGINAL_IMAGE%%/*}" == *:* ) ]]; then
    REGISTRY_TYPE="other"
    REGISTRY_DOMAIN=$(echo "$ORIGINAL_IMAGE" | cut -d'/' -f1)
    IMAGE_PATH=$(echo "$ORIGINAL_IMAGE" | cut -d'/' -f2-)
    
    # 替换域名中的 '.' 为 '-'
    MIRROR_DOMAIN=$(echo "$REGISTRY_DOMAIN" | cut -d'.' -f1)
    MIRROR_IMAGE="${MIRROR_BASE/./-${MIRROR_DOMAIN}.}/${IMAGE_PATH}"
else
    # 如果是 docker hub 的镜像
    if [[ "$ORIGINAL_IMAGE" == *"/"* ]]; then
        # 包含 '/' 但不是自定义域名，比如 prom/prometheus:v3.1.1
        MIRROR_IMAGE="${MIRROR_BASE}/${ORIGINAL_IMAGE}"
    else
        # 不包含 '/'，说明是官方镜像，比如 mysql:3.1.1
        MIRROR_IMAGE="${MIRROR_BASE}/library/${ORIGINAL_IMAGE}"
    fi
fi

echo "================ 镜像拉取转换 ================"
echo "原始镜像: $ORIGINAL_IMAGE"
echo "加速镜像: $MIRROR_IMAGE"
echo "=============================================="

# 2. 从加速器拉取镜像
echo "=> 正在拉取加速镜像..."
echo "docker pull "$MIRROR_IMAGE""
docker pull "$MIRROR_IMAGE"

# 检查拉取是否成功
if [ $? -ne 0 ]; then
    echo "❌ 拉取失败，请检查网络或镜像是否存在！"
    exit 1
fi

# 3. 重新打 Tag，改回原来的名字
echo "=> 正在重命名标签为: $ORIGINAL_IMAGE"
docker tag "$MIRROR_IMAGE" "$ORIGINAL_IMAGE"

# 4. 删除临时的加速镜像 Tag
echo "=> 正在清理临时的加速镜像 Tag..."
docker rmi "$MIRROR_IMAGE" > /dev/null

echo "✅ 搞定！现在你可以直接使用: $ORIGINAL_IMAGE"
