# 主用户账户 qings 的配置：权限组、Shell 环境、提示符与全局开发变量。

{ config, pkgs, ... }:

{
  users.users."qings" = {
    isNormalUser = true;
    description = "qingshanblue";
    extraGroups = [
      "networkmanager"
      "wheel"
      "seat"
      "tty"
      "input"
      "podman"
      "wireshark"
      "dialout"
      "plugdev"
    ];
    shell = pkgs.zsh;
    openssh.authorizedKeys.keys = [
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAICqmCl4hD4e1vYIa7yCE30jpCSutMYJgEF6fiw8s26l6 "
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIKBTik+UnY/ZAwXUBrQe903WrXWirnP3E52j7J1z2sxD "
    ];
  };

  # ---------- Shell 与命令行环境 ----------
  programs.zsh = {
    enable = true;
    enableCompletion = true;
    autosuggestions.enable = true;
    syntaxHighlighting.enable = true;
  };
  programs.starship.enable = true;

  # ---------- 环境管理与变量 ----------
  programs.direnv.enable = true;

  environment.sessionVariables = {
    NIXOS_OZONE_WL = "1";
    ELECTRON_OZONE_PLATFORM_HINT = "auto";
  };
  environment.variables = {
    EDITOR = "nvim";
  };
}
