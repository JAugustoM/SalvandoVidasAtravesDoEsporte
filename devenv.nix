{
  pkgs,
  lib,
  config,
  inputs,
  ...
}:

{
  packages = with pkgs; [
    dart
    flutter
    supabase-cli
  ];
}
