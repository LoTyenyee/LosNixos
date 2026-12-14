# 代理环境与 Sing-box：系统代理环境变量、Proxychains 与防火墙放行。

{ config, pkgs, ... }:

{
  # 系统服务全局代理环境变量
  systemd.globalEnvironment = {
    http_proxy  = "http://127.0.0.1:20122";
    https_proxy = "http://127.0.0.1:20122";
    all_proxy   = "socks5://127.0.0.1:20122";
    no_proxy    = "localhost,127.0.0.1,::1";
  };

  # ---------- Proxychains 终端代理 ----------
  programs.proxychains = {
    enable = true;
    proxies = {
      localProxy = {
        type = "socks5";
        host = "localhost";
        port = "20122";
      };
    };
  };

  # ---------- 代理与 Sing-box 相关端口放行 ----------
  networking.firewall.allowedTCPPorts = [ 20122 ];
  networking.firewall.allowedUDPPorts = [ 20122 ];
}
