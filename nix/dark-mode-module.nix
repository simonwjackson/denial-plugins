# A NixOS module: denial-dark-mode as a user service in Denial sessions.
#
# The service asks GeoClue for a city-level fix under the desktop id
# "denial-dark-mode". GeoClue answers only when its configuration allows that
# id; this module leaves that to the host, which owns its location policy:
#
#   services.geoclue2.appConfig.denial-dark-mode = {
#     isAllowed = true;
#     isSystem = true;
#     users = [ "<uid>" ];
#   };
#
# Without it the service uses the time zone's coordinates (zone1970.tab).
self:
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.services.denial-dark-mode;
in
{
  options.services.denial-dark-mode = {
    enable = lib.mkEnableOption "Denial's dark look on a schedule (the dark_mode plugin's service)";
    package = lib.mkOption {
      type = lib.types.package;
      default = self.packages.${pkgs.stdenv.hostPlatform.system}.denial-dark-mode;
      defaultText = lib.literalExpression "denial-plugins.packages.\${system}.denial-dark-mode";
      description = "The denial-dark-mode package.";
    };
    user = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      example = "simon";
      description = "Run only in this user's session; null runs it in every user's.";
    };
  };

  config = lib.mkIf cfg.enable {
    systemd.user.services.denial-dark-mode = {
      description = "Denial's dark look on a schedule";
      wantedBy = [ "graphical-session.target" ];
      partOf = [ "graphical-session.target" ];
      after = [ "graphical-session.target" ];
      unitConfig.ConditionUser = lib.mkIf (cfg.user != null) cfg.user;
      # zone1970.tab and the zones, from the same tzdata the system uses.
      environment.TZDIR = "${pkgs.tzdata}/share/zoneinfo";
      serviceConfig = {
        ExecStart = lib.getExe cfg.package;
        Restart = "on-failure";
        RestartSec = 5;
      };
    };
  };
}
