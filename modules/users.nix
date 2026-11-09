# 用户账户、udev 规则、Shell（zsh/starship/direnv）、全局环境变量。

{ config, pkgs, ... }:

{
  # ---------- 用户账户 ----------
  users.users."qings" = {
    isNormalUser = true;
    description = "qingshanblue";
    extraGroups = [ "networkmanager" "wheel" "seat" "tty" "input" "podman" "wireshark" "dialout" "plugdev"];
    shell = pkgs.zsh;
    openssh.authorizedKeys.keys = [
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAICqmCl4hD4e1vYIa7yCE30jpCSutMYJgEF6fiw8s26l6 "
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIKBTik+UnY/ZAwXUBrQe903WrXWirnP3E52j7J1z2sxD "
    ];
  };
  services.udev = {
    packages = [ pkgs.libsigrok pkgs.openocd ];
    extraRules = ''
      SUBSYSTEM=="usb", ATTR{idVendor}=="faed", ATTR{idProduct}=="4870", MODE="0666", TAG+="uaccess"
      SUBSYSTEM=="hidraw", ATTRS{idVendor}=="faed", ATTRS{idProduct}=="4870", MODE="0666", TAG+="uaccess"
      SUBSYSTEM=="usbmon", GROUP="wireshark", MODE="0640"
    '';
  };

  # ---------- Shell 与提示符 ----------
  programs.zsh = {
    enable = true;
    enableCompletion = true;
    autosuggestions.enable = true;
    syntaxHighlighting.enable = true;
    
  };
  programs.starship.enable = true;

  # ---------- 开发工具 ----------
  programs.direnv.enable = true;

  environment.sessionVariables = {
    NIXOS_OZONE_WL = "1";
    ELECTRON_OZONE_PLATFORM_HINT = "auto";
  };
  environment.variables = {
    EDITOR = "nvim";
  };
}
