{ config, lib, canoe, pkgs, ... }:

{
    imports =
        [ 
            ./hardware-configuration.nix
        ];

    # Bootloader.
    boot.loader.systemd-boot.enable = true;
    boot.loader.efi.canTouchEfiVariables = true;
    boot.loader.timeout = 3;

    boot.kernelModules = [
        "i2c-dev"
    ];
    boot.kernelPackages = pkgs.linuxPackages_latest;
    boot.kernelParams = [
        "quiet"
        "loglevel=3"
        "usbcore.autosuspend=-1"
        "threadirqs"
        "preempt=full"
    ];
    powerManagement.cpuFreqGovernor = "performance";

    boot.kernel.sysctl = {
        "vm.swappiness" = 10;
    };
    security.pam.loginLimits = [
        {
            domain = "@audio";
            item = "rtprio";
            type = "-";
            value = "95";
        }
        {
            domain = "@audio";
            item = "memlock";
            type = "-";
            value = "unlimited";
        }
        {
            domain = "@audio";
            item = "nice";
            type = "-";
            value = "-20";
        }
        {
            domain = "@audio";
            item = "nofile";
            type = "soft";
            value = "99999";
        }
        {
            domain = "@audio";
            item = "nofile";
            type = "hard";
            value = "99999";
        }
    ]; 

    services.udev = {
        extraRules = ''
            KERNEL=="rtc0", GROUP="audio"
            KERNEL=="hpet", GROUP="audio"
            DEVPATH=="/devices/virtual/misc/cpu_dma_latency", OWNER="root", GROUP="audio", MODE="0660"
        '';
    };
    services.xserver.xkb = {
        layout = "jp";
        options = "ctrl:nocaps";
    };

    console.useXkbConfig = true;

    systemd.settings.Manager = {
        DefaultTimeoutStopSec = "15s";
    }; 

    services.blueman.enable = true;

    services.sunshine = {
        enable = true;
        autoStart = false;
        capSysAdmin = true;
        openFirewall = true;
    };

    services.openssh = {
        enable = false;

        settings = {
            PasswordAuthentication = false;
            KbdInteractiveAuthentication = false;
            PermitRootLogin = "no";

            AllowUsers = [ "oliver" ];
        };

    };

    services.pulseaudio.enable = false;
    security.polkit.enable = true;
    security.rtkit.enable = true;

    services.pipewire = {
        enable = true;

        # Fix PipeWire 1.6.x leaving ALSA nodes permanently silent when
        # recovery fails (upstream commits 547e364b24 and cd7280f4ec), and
        # stop busy-looping on a disconnected PCM (4dfae311fd0a). None are in
        # a released PipeWire yet, so keep the patch until nixpkgs ships them.
        # Symptom without this: ULN-8 (USB ALSA) mutes after a few minutes and
        # never recovers until pipewire/wireplumber is restarted.
        package = pkgs.pipewire.overrideAttrs (old: {
            patches = (old.patches or []) ++ [
                ./pipewire-1.6.11-alsa-recover.patch
            ];
        });

        alsa.enable = true;
        alsa.support32Bit = true;
        # jack.enable = true; # deprecated: use pw-jack wrapper or pipewire.jack package instead
        pulse.enable = true;

        wireplumber.extraConfig = {
            "10-default-volume" = {
                "wireplumber.settings"."device.routes.default-sink-volume" = 0.99;
            };

            # ULN-8: input and output
            "51-uln8-no-suspend" = {
                "monitor.alsa.rules" = [
                    {
                        matches = [
                            {
                                "node.name" =
                                    "~alsa_(input|output)\\.usb-Metric_Halo_ULN-8_47202_8x8-00\\.pro-(input|output)-0";
                            }
                        ];
                        actions.update-props = {
                            "session.suspend-timeout-seconds" = 0;
                            "audio.allowed-rates" = [ 44100 48000 88200 96000 ];
                            "audio.rate" = 44100;
                            "channelmix.normalize" = false;
                            "resample.quality" = 10;
                            "node.pause-on-idle" = false;
                            "node.lock-quantum" = true;

                            # ALSA stability
                            # Do not let snd_pcm_link() tie the ULN-8 capture
                            # and playback PCMs together. Wine VLC's cork/flush
                            # seek storm makes the graph activate/deactivate
                            # its stream tens of times per second; if an XRun
                            # hits the linked group, recover's drop/prepare/start
                            # return success but capture stays RUNNING with
                            # hw_ptr=0 and never recovers. Independent PCMs
                            # each recover normally; they still share the same
                            # hardware clock and node.group, so full duplex
                            # stays in sync.
                            "api.alsa.auto-link" = false;
                            # PipeWire's ACP marks 1-in/1-out devices as "pro" and
                            # forces disable-tsched, which skips the automatic
                            # capture-jitter headroom. With headroom=0 any 10us
                            # of jitter counts as an xrun while VLC seeks. A small
                            # headroom (~5.8ms @44.1k) roughly halves seek xruns.
                            "api.alsa.headroom" = 256;
                            #"api.alsa.period-size" = 512;
                            #"api.alsa.headroom" = 8192;
                        };
                    }
                ];
            };

            # Also enforce pause-on-idle=false at node rule level (monitor.alsa.rules
            # alone was not taking effect for node.pause-on-idle on this setup).
            "51-uln8-node-no-pause" = {
                "node.rules" = [
                    {
                        matches = [
                            {
                                "node.name" = "~alsa_(input|output)\\.usb-Metric_Halo_ULN-8_.*";
                            }
                        ];
                        actions.update-props = {
                            "node.pause-on-idle" = false;
                        };
                    }
                ];
            };

            # Babyface: input and output
            "52-babyface-no-suspend" = {
                "monitor.alsa.rules" = [
                    {
                        matches = [
                            {
                                "node.name" =
                                    "~alsa_(input|output)\\.usb-RME_Babyface__23512006__343D0E4DB0A72C8-00\\.pro-(input|output)-0";
                            }
                        ];
                        actions.update-props = {
                            "alsa-resolution-bits" = 32;
                            "session.suspend-timeout-seconds" = 0;
                            "audio.allowed-rates" = [ 44100 48000 88200 96000 ];
                            "audio.rate" = 44100;
                            "channelmix.normalize" = false;
                            "resample.quality" = 10;
                            "node.pause-on-idle" = false;
                            "node.lock-quantum" = true;

                            # ALSA stability
                            #"api.alsa.period-size" = 512;
                            #"api.alsa.headroom" = 8192;
                        };
                    }
                ];
            };
        };

        # PipeWire graph configuration
        extraConfig.pipewire."10-audio" = {
            "context.properties" = {
                "default.clock.rate" = 44100;
                "default.clock.allowed-rates" = [ 44100 ];
                "default.clock.quantum" = 512;
                "default.clock.min-quantum" = 512;
                "default.clock.max-quantum" = 512;
            };
        };

        # JACK realtime priority
        extraConfig.jack."10-realtime" = {
            "module.rt.args" = {
                "rt.prio" = 83;
            };
        };
    };


    networking.hostName = "nixos"; # Define your hostname.
    #networking.wireless.enable = true;  # Enables wireless support via wpa_supplicant.
    networking.networkmanager.ensureProfiles.profiles."direct-ethernet" = {
        connection = {
            id = "direct-ethernet";
            type = "ethernet";
            interface-name = "enp3s0";
        };

        ipv4 = {
            method = "manual";
            address = "192.168.10.42";
        };

        ipv6.method = "disabled";
    };

    networking.networkmanager.enable = true;
    networking.firewall.enable = true;
    hardware.bluetooth = {
        enable = true;
        powerOnBoot = true;
    };
    hardware.logitech.wireless.enable = true;
    hardware.graphics.enable = true;
    hardware.i2c.enable = true;

    time.timeZone = "Asia/Tokyo";
    i18n.defaultLocale = "en_US.UTF-8";
    i18n.inputMethod = { 
        enable = true;
        type = "fcitx5";

        fcitx5 = {
            waylandFrontend = true;
            addons = with pkgs; [
                fcitx5-mozc
                fcitx5-gtk
            ];
            settings.addons.classicui.globalSection = {
                Theme = "default";
            };
        };
    };

    # Needed for scripts/toggle-colorscheme.sh to work for gtk apps like thunar and mousepad:
    #environment.pathsToLink = [ 
        #"/share/applications"
        #"/share/xdg-desktop-portal" 
    #];
    #environment.sessionVariables.XDG_DATA_DIRS = [
      #"${pkgs.gsettings-desktop-schemas}/share/gsettings-schemas/${pkgs.gsettings-desktop-schemas.name}"
      #"${pkgs.gtk4}/share/gsettings-schemas/${pkgs.gtk4.name}"
    #];

    # This sets pulse audio latency (also vlc in wine) to 551 quant
    environment.sessionVariables.PULSE_LATENCY_MSEC = "50";

    # Define a user account. Don't forget to set a password with ‘passwd’.
    users.users."oliver" = {
        isNormalUser = true;
        description = "Oliver Grimm";
        extraGroups = [ "networkmanager" "wheel" "audio"];
        packages = with pkgs; [
        ];
    };

    fonts.packages = with pkgs; [
        aporetic
        inter-nerdfont
        nerd-fonts.jetbrains-mono
        nerd-fonts.noto
        nerd-fonts.adwaita-mono
        noto-fonts-cjk-sans
        noto-fonts-cjk-serif
        maple-mono.NF
        commit-mono
    ];

    nixpkgs.config.allowUnfree = true;


    environment.systemPackages = with pkgs; [
        vim 
        ethtool
        dunst
        libnotify
        rtkit
    ];

    environment.variables.EDITOR = "vim";

    environment.plasma6.excludePackages = with pkgs; [
        kdePackages.elisa # Music player
            kdePackages.kdepim-runtime # Akonadi agents
            kdePackages.kmahjongg
            kdePackages.kmines
            kdePackages.konversation # IRC client
            #kdePackages.kpat # Solitaire
            #kdePackages.ksudoku
            kdePackages.ktorrent
    ];

    services.dbus.packages = [pkgs.dunst];

    systemd.services.disable-ethernet-ee = {
        description = "Disable Ethernet Energy Efficient Ethernet";
        after = [ "network-pre.target" ];
        wants = [ "network-pre.target" ];

        serviceConfig = {
            Type = "oneshot";
            ExecStart = "${pkgs.ethtool}/bin/ethtool --set-eee enp3s0 eee off";
            RemainAfterExit = true;
        };
    };

    systemd.user.settings.Manager = {
        DefaultLimitRTPRIO = 95;
        DefaultLimitMEMLOCK = "infinity";
    };

    nix.settings.experimental-features = [ "nix-command" "flakes" ];

    services.gvfs.enable = true; # Mount, trash, and other functionalities
        services.udisks2.enable = true;


    services.displayManager = {

        autoLogin = {
            enable = true;
            user = "oliver";
        };

        #defaultSession = "hyprland-uwsm";
        defaultSession = "mango";
        #defaultSession = "rediwm";
        #defaultSession = "none+jwm";
        #defaultSession = "none+icewm";
        #defaultSession = "plasma";

        sddm = {
            enable = true;
            wayland.enable = true;
        };
    };
    services.desktopManager.plasma6.enable = true;
    #services.getty = {
    #    autologinUser = "oliver";
    #    autologinOnce = true;
    #};

    #environment.loginShellInit = ''
    #    [[ "$(tty)" == /dev/tty1 ]] && sway
    #'';

    programs.mango.enable = true;
    #programs.dms-shell.enable = true;

    #programs.hyprland = {
    #    enable = true;
    #    withUWSM = true;
    #    xwayland.enable = true;
    #};

    #programs.rediwm.enable = true;

    programs.gnome-disks.enable = true;

    services.xserver = {
        enable = true;
        ## for 4k:
        ##xrandr --output HDMI-A-0 --mode 3840x2160 --rate 120
        #displayManager.sessionCommands = ''
        #xrandr --output HDMI-A-0 --mode 1024x768 --rate 60
        #'';
        ## for 4k:
        #dpi = 192;
        ## also change rofi dpi in openbox.rc
        #dpi = 86;
        deviceSection = '' Option "TearFree" "true" '';
        videoDrivers = [ "amdgpu" ];
        #xkb.layout = "jp";
        #xkb.options = "ctrl:nocaps";
        autoRepeatDelay = 250;
        autoRepeatInterval = 30;
        #desktopManager = {
            #xterm.enable = true;
            #xfce.enable = true;
        #};
        #windowManager.openbox.enable = true;
        windowManager.icewm.enable = true;
        windowManager.jwm.enable = true;
        windowManager.awesome.enable = true;
    };

    services.libinput = {
        enable = true;
        mouse = {
            naturalScrolling = true;
            accelSpeed = "-0.85";
        };
        touchpad = {
            naturalScrolling = true;
        };
    };


    programs.xfconf.enable = true;
    programs.localsend.enable = true;
    programs.steam.enable = true;

    system.stateVersion = "26.05"; # Did you read the comment?
}
