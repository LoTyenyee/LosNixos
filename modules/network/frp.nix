# 反向代理：frpc 客户端，把本机服务经公网服务器暴露出去。
# 需要改的：user / serverAddr / serverPort / proxies；token 放 /etc/nixos/secrets/frpc.env
# 语法提醒：这是 Nix 不是 TOML——每个属性以 ; 结尾，嵌套用 auth = { ... };
#           proxies 是「属性集列表」[ { ... } ]，不是 [[proxies]]。

{ config, pkgs, ... }:

{
  services.frp.instances.frpc = {
    enable = false;  # 暂时停用，配置保留；重新启用时改回 true 并运行 nixos-rebuild switch
    role = "client";

    # systemd 以 root 读入后再降权，避免 token 出现在世界可读的 nix store 里
    # 字符串路径（非路径字面量）：flake 纯求值模式下禁止引用 store 外的字面量路径
    environmentFiles = [ "/etc/nixos/secrets/frpc.env" ];

    settings = {
      # 服务商分配的隧道用户名（会拼成 {user}.{proxy}）
      user = "s-000l8s4ff8b25a";
      auth.method = "token";
      auth.token = "{{ .Envs.FRP_TOKEN }}";  # 由 environmentFiles 注入

      serverAddr = "frp-cup.com";
      serverPort = 8088;

      transport.tls.enable = false;
      transport.tls.disableCustomTLSFirstByte = false;

      # ---------- 穿透规则：按需增删 ----------
      # localPort 必须是本机真实在监听的端口（ss -ltn 可查），否则隧道通但连不上
      proxies = [
        {
          # id = 29954219
          name = "qingshanblue";
          type = "tcp";
          localIP = "127.0.0.1";
          localPort = 6185;
          remotePort = 22934;
        }
      ];
    };
  };

  # 本机做服务端时换成（另放行端口）：
  #   services.frp.instances.frps = {
  #     enable = true; role = "server";
  #     settings = { bindPort = 8088; auth.method = "token";
  #                  auth.token = "{{ .Envs.FRP_TOKEN }}"; };
  #   };
  #   networking.firewall.allowedTCPPorts = [ 8088 ];
}