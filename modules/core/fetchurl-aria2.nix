# 下载加速：把 unfree 大包（目前是 vscode）的 fetchurl 换成 aria2 多连接下载。
#
# 背景：本机网络对单条 TCP 连接限速 ~50KB/s（走代理和直连一样），而 nixpkgs 的
# fetchurl 用单连接 curl。vscode 是 unfree、不在 cache.nixos.org 里，每次 nixpkgs
# 升级 bump 版本都要本机重下 ~346MB 的 VSCode tar.gz（单连接约 2 小时）；aria2 开
# 多条连接分片下载实测快一个数量级。
#
# 做法：nixpkgs 的 vscode.nix 把 fetchurl 当函数参数，这里用 overlay 只替换 vscode
# 收到的 fetchurl。新的固定输出 derivation 的 name / outputHash / flat 模式与原版
# 一致，因此输出 store 路径不变（例如 ...-VSCode_1.150.0_linux-x64.tar.gz 仍是同一个
# hash 路径），只是下载器换成 aria2；vscode.fhs 与 vscodeServer 也一并受益。
# 以后别的包若也遇到单连接下载慢，可按同样方式单独覆盖（不建议全局替换 fetchurl）。

{ config, pkgs, lib, ... }:

let
  # 只实现 vscode.nix 实际用到的 fetchurl 参数：{ name, url, hash }。
  # 输出 hash/路径与 nixpkgs fetchurl 完全一致，仅 builder 不同。
  mkFetchurlAria2 = pkgs: { name, url, hash, ... }:
    pkgs.stdenvNoCC.mkDerivation {
      inherit name;
      outputHash = hash;
      outputHashMode = "flat";
      preferLocalBuild = true;
      nativeBuildInputs = [ pkgs.aria2 ];

      builder = pkgs.writeShellScript "fetchurl-aria2-builder" ''
        set -euo pipefail
        cd "''${TMPDIR:-$PWD}"
        echo "fetchurl(aria2): ${url}"
        # 直连多线程（不走代理；代理也是单连接限速）
        unset http_proxy https_proxy all_proxy HTTP_PROXY HTTPS_PROXY ALL_PROXY no_proxy NO_PROXY
        ${lib.getExe pkgs.aria2} \
          --dir="$PWD" --out=dl \
          --split=16 --max-connection-per-server=16 --min-split-size=1M \
          --file-allocation=none \
          --allow-overwrite=true --auto-file-renaming=false \
          --max-tries=8 --retry-wait=3 --connect-timeout=30 \
          --ca-certificate=${pkgs.cacert}/etc/ssl/certs/ca-bundle.crt \
          --console-log-level=notice --summary-interval=10 \
          ${lib.escapeShellArg url}
        mv "$PWD/dl" "$out"
      '';
    };
in
{
  nixpkgs.overlays = [
    (final: prev: {
      vscode = prev.vscode.override {
        fetchurl = mkFetchurlAria2 final;
      };
    })
  ];
}
