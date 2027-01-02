# Guest additions for the irori-spotify plugin's dev VM (loaded via QSDEV_EXTRA_MODULES):
# python3 lets the plugin catch the OAuth redirect on 127.0.0.1 by itself instead of
# falling back to pasting the redirect address.
{ pkgs, ... }:
{
  environment.systemPackages = [ pkgs.python3 ];
}
