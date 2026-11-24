# 反向代理：frpc 客户端，把本机服务经公网服务器暴露出去。
# 需要你改的只有 settings 里的 serverAddr / serverPort / proxies；token 单独放
# /etc/nixos/secrets/frpc.env（含明文凭据，不入 git、不进 /nix/store）。

{ config, pkgs, ... }:

{
  services.frp.instances.frpc = {
    enable = true;
    role = "client";

    # systemd 以 root 读入后再降权，避免 token 出现在世界可读的 nix store 里
    # 字符串路径（非路径字面量）：flake 纯求值模式下禁止引用 store 外的字面量路径
    environmentFiles = [ "/etc/nixos/secrets/frpc.env" ];

    settings = {
      serverAddr = "frp.example.com";  # ← 公网服务器地址
      serverPort = 7000;               # ← 服务端 bindPort

      auth.method = "token";
      auth.token = "{{ .Envs.FRP_TOKEN }}";  # 由 environmentFiles 注入

      # ---------- 穿透规则：按需增删，示例默认全部注释 ----------
      # SSH：服务器 6000 → 本机 2222
      # [[proxies]]
      # name = "ssh"
      # type = "tcp"
      # localIP = "127.0.0.1"
      # localPort = 2222
      # remotePort = 6000

      # Web：服务器 8080 → 本机 3000
      # [[proxies]]
      # name = "web"
      # type = "tcp"
      # localIP = "127.0.0.1"
      # localPort = 3000
      # remotePort = 8080
    };
  };

  # 本机做服务端时换成（另放行端口）：
  #   services.frp.instances.frps = {
  #     enable = true; role = "server";
  #     settings = { bindPort = 7000; auth.method = "token";
  #                  auth.token = "{{ .Envs.FRP_TOKEN }}"; };
  #   };
  #   networking.firewall.allowedTCPPorts = [ 7000 ];
}