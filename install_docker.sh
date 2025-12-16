#!/bin/sh

# 检查root权限
if [ $EUID -ne 0 ]; then
    echo "请使用root权限运行本脚本"
    exit 1
fi

# 检查系统版本
if [ -f /etc/os-release ]; then
    . /etc/os-release
    # 支持Ubuntu/Debian和RockyLinux/CentOS/RHEL
    case "$ID" in
        ubuntu|debian)
            PACKAGE_MANAGER="apt"
            echo "检测到 $ID 系统，使用 apt 包管理器"
            ;;
        rocky|centos|rhel|almalinux)
            PACKAGE_MANAGER="yum"
            echo "检测到 $ID 系统，使用 yum 包管理器"
            ;;
        *)
            echo "该脚本只支持Ubuntu/Debian/RockyLinux/CentOS/RHEL系统执行"
            exit 1
            ;;
    esac
else
    echo "无法确定系统版本，该脚本只支持Ubuntu/Debian/RockyLinux/CentOS/RHEL系统执行"
    exit 1
fi

# 根据系统类型安装curl
if ! command -v curl &> /dev/null; then
    echo "未检测到curl，正在安装..."
    case $PACKAGE_MANAGER in
        apt)
            apt update
            apt install -y curl
            ;;
        yum)
            yum install -y curl
            ;;
    esac
fi

# 检查Docker安装
if ! command -v docker &> /dev/null; then
    echo "未检测到Docker，正在安装..."
    
    case $PACKAGE_MANAGER in
        apt)
            # Ubuntu/Debian系统安装Docker
            DISTRO=$(lsb_release -cs)
            MIRROR_URL="https://mirrors.aliyun.com/docker-ce/linux/ubuntu"
            GPG_URL="https://mirrors.aliyun.com/docker-ce/linux/ubuntu/gpg"
            
            # 安装基础依赖
            apt update
            apt install -y apt-transport-https ca-certificates curl software-properties-common gnupg
            
            # 创建密钥目录并添加国内镜像源密钥
            mkdir -p /etc/apt/keyrings
            curl -fsSL "$GPG_URL" | gpg --dearmor -o /etc/apt/keyrings/docker.gpg
            
            # 添加国内镜像源
            echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.gpg] $MIRROR_URL $DISTRO stable" \
                > /etc/apt/sources.list.d/docker.list
            
            # 安装Docker
            apt update
            apt install -y docker-ce docker-ce-cli containerd.io
            ;;
            
        yum)
            # RockyLinux/CentOS/RHEL系统安装Docker
            # 卸载旧版本
            yum remove -y docker \
                          docker-client \
                          docker-client-latest \
                          docker-common \
                          docker-latest \
                          docker-latest-logrotate \
                          docker-logrotate \
                          docker-engine
            
            # 安装依赖
            yum install -y yum-utils device-mapper-persistent-data lvm2
            
            # 添加Docker官方仓库（使用国内镜像源）
            yum-config-manager --add-repo https://mirrors.aliyun.com/docker-ce/linux/centos/docker-ce.repo
            
            # 安装Docker
            yum install -y docker-ce docker-ce-cli containerd.io
            
            # 创建docker组（如果不存在）
            if ! getent group docker > /dev/null 2>&1; then
                groupadd docker
            fi
            ;;
    esac
    
    # 启动并启用Docker服务
    if command -v systemctl &> /dev/null; then
        systemctl start docker
        systemctl enable docker
    else
        # 对于没有systemctl的旧系统
        service docker start
        chkconfig docker on
    fi
    
    # 检查是否安装成功
    if docker --version; then
        echo "Docker安装完成！"
    else
        echo "Docker安装失败，请检查日志。"
        exit 1
    fi
else
    echo "Docker已安装"
fi

# Docker镜像源配置
echo "请选择要使用的Docker镜像源："
echo "1) 轩辕镜像 (推荐)"
echo "2) 腾讯云镜像源"
echo "3) 中科大镜像源"
echo "4) 网易163镜像源"
echo "5) 华为云镜像源"
echo "6) 阿里云镜像源"
echo "7) 自定义镜像源"
echo "8) 跳过配置"

read -p "请输入选择 [1-8]: " MIRROR_CHOICE

case $MIRROR_CHOICE in
    1) MIRROR_URL="https://docker.xuanyuan.me" ;; 
    2) MIRROR_URL="https://mirror.ccs.tencentyun.com" ;; 
    3) MIRROR_URL="https://docker.mirrors.ustc.edu.cn" ;; 
    4) MIRROR_URL="https://hub-mirror.c.163.com" ;; 
    5) MIRROR_URL="https://05f073ad3c0010ea0f4bc00b7105ec20.mirror.swr.myhuaweicloud.com" ;; 
    6) MIRROR_URL="https://registry.aliyuncs.com" ;; 
    7) read -p "请输入完整的镜像源URL: " MIRROR_URL ;; 
    8) MIRROR_URL="" ;; 
    *) echo "无效选择，跳过配置"; MIRROR_URL="" ;;
esac

if [ -n "$MIRROR_URL" ]; then
    mkdir -p /etc/docker
    if [ -f /etc/docker/daemon.json ]; then
        cp /etc/docker/daemon.json /etc/docker/daemon.json.bak
        echo "已备份原有配置文件: /etc/docker/daemon.json.bak"
    fi
    
    # 对于RockyLinux系统，可能需要调整DNS配置
    case $PACKAGE_MANAGER in
        apt)
            cat > /etc/docker/daemon.json <<EOF
{
    "dns": ["8.8.8.8", "114.114.114.114"],
    "registry-mirrors": ["$MIRROR_URL"]
}
EOF
            ;;
        yum)
            # RockyLinux系统可能已经有DNS配置，我们添加镜像源配置
            if [ -f /etc/docker/daemon.json ]; then
                # 如果已有配置文件，使用jq添加镜像源配置
                if command -v jq &> /dev/null; then
                    jq --arg url "$MIRROR_URL" '. + {"registry-mirrors": [$url]}' /etc/docker/daemon.json > /tmp/daemon.json.tmp && mv /tmp/daemon.json.tmp /etc/docker/daemon.json
                else
                    # 如果没有jq，创建新配置
                    cat > /etc/docker/daemon.json <<EOF
{
    "registry-mirrors": ["$MIRROR_URL"]
}
EOF
                fi
            else
                # 如果没有配置文件，创建新配置
                cat > /etc/docker/daemon.json <<EOF
{
    "registry-mirrors": ["$MIRROR_URL"]
}
EOF
            fi
            ;;
    esac
    
    echo "已成功添加镜像源: $MIRROR_URL"
    
    # 重启Docker服务
    if command -v systemctl &> /dev/null; then
        echo "开始重启Docker服务..."
        systemctl restart docker.service
        echo "Docker服务重启完成"
    else
        echo "开始重启Docker服务..."
        service docker restart
        echo "Docker服务重启完成"
    fi
    
    # 验证镜像源配置
    if docker info | grep -q "$MIRROR_URL"; then
        echo "Docker镜像源配置验证成功"
    else
        echo "注意: 镜像源配置可能未生效，请检查配置"
    fi
fi

# 安装Docker Compose（如果需要）
if ! command -v docker-compose &> /dev/null && ! command -v docker &> /dev/null; then
    echo "检测到未安装Docker Compose，是否安装？(y/n)"
    read -p "请输入 [y/n]: " INSTALL_COMPOSE
    
    if [ "$INSTALL_COMPOSE" = "y" ] || [ "$INSTALL_COMPOSE" = "Y" ]; then
        echo "正在安装Docker Compose..."
        DOCKER_COMPOSE_VERSION="v2.20.0"
        
        # 下载Docker Compose二进制文件
        curl -L "https://github.com/docker/compose/releases/download/${DOCKER_COMPOSE_VERSION}/docker-compose-$(uname -s)-$(uname -m)" \
            -o /usr/local/bin/docker-compose
        
        # 添加执行权限
        chmod +x /usr/local/bin/docker-compose
        
        # 创建软链接（如果需要）
        ln -sf /usr/local/bin/docker-compose /usr/bin/docker-compose 2>/dev/null || true
        
        # 验证安装
        if docker-compose --version; then
            echo "Docker Compose安装完成！"
        else
            echo "Docker Compose安装失败"
        fi
    fi
fi

echo ""
echo "================================================"
echo "Docker安装和配置完成"
echo "系统类型: $ID"
echo "Docker版本: $(docker --version | cut -d' ' -f3 | cut -d',' -f1)"
if [ -f /usr/local/bin/docker-compose ]; then
    echo "Docker Compose版本: $(docker-compose --version | cut -d' ' -f3 | cut -d',' -f1)"
fi
echo "================================================"
