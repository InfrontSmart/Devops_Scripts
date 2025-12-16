#!/bin/sh

# 检查root权限
if [ $EUID -ne 0 ]; then
    echo "请使用root权限运行本脚本"
    exit 1
fi

# 检查系统版本
if [ -f /etc/os-release ]; then
    . /etc/os-release
    if [ "$ID" != "debian" ] && [ "$ID" != "ubuntu" ]; then
        echo "该脚本只支持Debian/Ubuntu系统执行"
        exit 1
    fi
else
    echo "无法确定系统版本，该脚本只支持Debian/Ubuntu系统执行"
    exit 1
fi

# 检查curl安装
if ! command -v curl &> /dev/null; then
    echo "未检测到curl，正在安装..."
    apt update
    apt install -y curl
fi

# 检查Docker安装
if ! command -v docker &> /dev/null; then
    echo "未检测到Docker，正在安装..."
    
    # 使用国内镜像源替代官方源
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
    
    # 启动服务
    systemctl start docker
    systemctl enable docker
    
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
    fi
    cat > /etc/docker/daemon.json <<EOF
{
    "dns": ["8.8.8.8", "114.114.114.114"],
    "registry-mirrors": ["$MIRROR_URL"]
}
EOF
    echo "已成功添加镜像源: $MIRROR_URL"
    echo "开始重启Docker服务..."
    systemctl restart docker.service
    echo "Docker服务重启完成"
fi

echo "Docker安装和配置完成"
