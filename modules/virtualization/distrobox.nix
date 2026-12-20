# Distrobox：在 rootless Podman 里运行其他发行版用户态容器。
#
# 容器内通过 apt 等命令式方式安装的软件与 Flatpak 一样属于不可复现状态，
# 不纳入 NixOS 声明式配置；这里只保留最基础的安装与启动配置。
{ pkgs, ... }:

{
  environment.systemPackages = [
    pkgs.distrobox
  ];

  # distrobox enter 默认把宿主完整 PATH 带进容器，NixOS 的 /run/current-system
  # 与 /nix 在容器内可见，会遮蔽 Ubuntu 自带的 sudo/curl/apt；打开 clean-path，
  # 让容器内 PATH 回到标准 FHS 顺序。
  environment.sessionVariables.DBX_CONTAINER_CLEAN_PATH = "1";

  environment.etc."distrobox/distrobox.conf".text = ''
    container_manager="podman"
    distrobox_default_image="docker.io/library/ubuntu:22.04"
    container_additional_volumes="/nix:/nix"
  '';

  # distrobox-export --bin 默认把包装脚本放到 ~/.local/bin。
  programs.zsh.interactiveShellInit = ''
    case ":$PATH:" in
      *":$HOME/.local/bin:"*) ;;
      *) export PATH="$HOME/.local/bin:$PATH" ;;
    esac
  '';
}
