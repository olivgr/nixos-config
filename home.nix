 { lib, config, pkgs, reaper, nixpkgs-unstable, ... }:

 let 
    unstable = import nixpkgs-unstable {
        system = pkgs.stdenv.hostPlatform.system;
        config.allowUnfree = true;
    };

    # Start REAPER only after WirePlumber has registered the ULN-8 node/ports.
    # pipewire-jack resolves system:playback_* exactly once, at audio init, so
    # if REAPER starts first it stays silently unlinked until it is restarted.
    reaperWait = pkgs.writeShellScriptBin "reaper-wait" ''
      set -u

      # Make sure the session audio services are up (no-op if already running).
      systemctl --user start pipewire.service pipewire-pulse.service wireplumber.service 2>/dev/null || true

      # Wait up to ~30s for the ULN-8 sink and source ports to exist.
      for _ in $(seq 1 150); do
        if pw-link -i 2>/dev/null | grep -qE '^alsa_output\.usb-Metric_Halo_ULN-8_.*:playback_AUX0$' &&
           pw-link -o 2>/dev/null | grep -qE '^alsa_input\.usb-Metric_Halo_ULN-8_.*:capture_AUX0$'; then
          exec pw-jack reaper "$@"
        fi
        sleep 0.2
      done

      # Timed out: still start REAPER rather than blocking the user.
      echo "reaper-wait: timed out waiting for the ULN-8 playback ports; starting REAPER anyway" >&2
      exec pw-jack reaper "$@"
    '';

    # Play a short startup chime through the ULN-8 once it appears.
    # If the ULN-8 is not connected at login, wait up to 30s and exit silently
    # without falling back to any other output device.
    startupChimeSound = ./assets/startup-chime.wav;
    startupChime = pkgs.writeShellApplication {
      name = "startup-chime";
      runtimeInputs = with pkgs; [
        coreutils
        pulseaudio
        systemd
      ];
      text = ''
        # Make sure the session audio services are running (no-op if already up).
        systemctl --user start pipewire.service pipewire-pulse.service wireplumber.service 2>/dev/null || true

        sink=""
        for _ in $(seq 1 150); do
          while read -r _ name _; do
            case "$name" in
              alsa_output.usb-Metric_Halo_ULN-8_*)
                sink="$name"
                break
                ;;
            esac
          done < <(pactl list short sinks 2>/dev/null || true)
          if [ -n "$sink" ]; then
            break
          fi
          sleep 0.2
        done

        if [ -n "$sink" ]; then
          # Give PipeWire a moment to finish activating the newly appeared node.
          sleep 0.5
          paplay --device="$sink" \
                 --stream-name="startup-chime" \
                 --volume=46286 \
                 "${startupChimeSound}"
        fi
      '';
    };
    in

{

    home.username = "oliver";
    home.homeDirectory = "/home/oliver";
    home.stateVersion = "26.05";
    home.file.".config/openbox/rc.xml".source = ./.config/openbox/rc.xml;
    home.file.".config/openbox/autostart".source = ./.config/openbox/autostart;

    dconf.enable = true;
    dconf.settings = {
        "org/gnome/nautilus/window-state" = {
          initial-size = lib.hm.gvariant.mkTuple [
            (lib.hm.gvariant.mkInt32 700)
            (lib.hm.gvariant.mkInt32 500)
          ];
        };
      };

    programs.neovide.enable = true;
    programs.lazygit.enable = true;
    programs.reaper = {
        enable = true;
        configPath = "${config.home.homeDirectory}/.config/REAPER";

        extensions = {
            reapack.enable = true;
            sws = {
                enable = true;
                colors = [
                    "#F5E0E6"
                        "#F2CDCD"
                        "#F5C2E7"
                        "#CBA6F7"
                ];
            };
        };

        preferences = {
            general.startupSettings.showSplashScreenOnStartup = false;
            #project.trackSendDefaults.trackVolumeFaderGain = -10.0;
            plugIns.reascript.python.enable = true;
        };
    }; 


    # for automatically activating nix-shell on directory enter
    programs.direnv= {
        enable = true;
        nix-direnv.enable = true;
    };
    programs.git = {
        enable = true;
        settings = {
            user = {
                name = "Oliver Grimm";
                email = "olivergrimm@fastmail.fm";
            };
            init.defaultBranch = "main";
            alias = {
                lg = "log --oneline --graph";
            };
        };
    };
    xdg.portal = {
        enable = true;

        extraPortals = with pkgs; [
            #xdg-desktop-portal-hyprland
            xdg-desktop-portal-gtk
        ];

        config.common.default = "gtk";
        #config.hyprland = {
            #default = "hyprland;gtk";
        #};
    };

    programs.bash = {
        enable = true;
        shellAliases = {
            gs = "git status";
            ls = "eza";
            ll = "eza -l --header --git";
            la = "eza -la --header --git";
            tree = "eza -tree --git";
            va = "cd ~/.wine/drive_c/VASP";
            kate = "WINEDEBUG=-all wine '/home/oliver/.wine/drive_c/Program Files/Kate/bin/kate.exe'";
            n = "nvim";
            update = "~/nixos/scripts/update.sh";
            upgrade = "~/nixos/scripts/upgrade.sh";
        };
        initExtra = ''
            export WWW_HOME="https://lite.duckduckgo.com/lite"
            #export PS1='\[\e[34m\]\h \[\e[38;5;76m\]\u@\h\[\e[0m\] in \[\e[38;5;32m\]\w\[\e[0m\] \\$ '
            #---------------------------------------------------------------------------
            # Prompt
            #---------------------------------------------------------------------------
            RED="\033[0;31m"
            BROWN="\033[0;33m"
            GREY="\033[0;97m"
            GREEN="\033[0;32m"
            BLUE="\033[0;34m"
            PS_CLEAR="\033[0m"
            SCREEN_ESC="\033k\033\134"

            COLOR1="''${BLUE}"
            COLOR2="''${BLUE}"
            P="\$"

            prompt_simple() {
              unset PROMPT_COMMAND
              PS1="\W\$(parse_git_branch) → "
              PS2="> "
            }

            prompt_compact() {
              unset PROMPT_COMMAND
              PS1="''${COLOR1}''${P}''${PS_CLEAR} "
              PS2="> "
            }

            prompt_color() {
              PS1="\[\e[0;34m\]\h \[\e[0;32m\]\W\$(parse_git_branch) → \[\e[0;97m\]"
              PS2="\[\e[33;1m\]continue \[\e[0m\]\[\e[1m\]> "
            }

            parse_git_branch() {
              local branch
              local staged=""
              local unstaged=""

              branch=$(git symbolic-ref --short HEAD 2>/dev/null) || return 1

              # Staged changes: index differs from HEAD
              if ! git diff --cached --quiet 2>/dev/null; then
                staged="+"
              fi

              # Unstaged changes: working tree differs from index
              if ! git diff --quiet 2>/dev/null; then
                unstaged="!"
              fi
                    
              printf ' %s%s%s' "$branch" "$staged" "$unstaged"
            }

            test -n "$PS1" &&
            prompt_color

            eval "$(direnv hook bash)"
        '';

        bashrcExtra = ''
            PROMPT_COMMAND='printf "\033]0;%s\007" "$PWD"'
            if [[ -n "$SSH_CONNECTION" ]]; then 
                export XDG_RUNTIME_DIR="/run/user/$(id -u)"
                    export WAYLAND_DISPLAY="wayland-1"
                    export DISPLAY=":0"
                    fi
                    '';

    };

    programs.foot = {
        enable = true;
        settings = {
            main = {
                font = "monospace:size=12";
                include = "~/.config/foot/themes/chiba-dark";
            };
        };
    };
    
    programs.alacritty = {
        enable = true;
        settings = {
            font = {
                normal = {
                    family = "IosevkaTerm Nerd Font";
                    style = "Regular";
                };
                size = 13.0;
            };
            window = {
                dynamic_title = true;
                dimensions = {
                    columns = 84;
                    lines = 24;
                };
            };
            #window.decorations = "none";
            #window.opacity = 0.8;

            keyboard.bindings = [
            { key = "Plus";			mods = "Control|Shift";	action = "IncreaseFontSize"; }
            { key = "Semicolon";	mods = "Control";		action = "DecreaseFontSize"; }
            { key = "Key0";			mods = "Control";		action = "ResetFontSize"; }
            ];	
        };
    };

    programs.fd.enable = true;
    programs.fzf = {
        enable = true;
        #enableNushellIntegration = false;
        defaultCommand = "fd --type f";
        fileWidget.command = "fd --type f";
        changeDirWidget.command = "fd --type d";
    };

    programs.onlyoffice.enable = true;
    programs.quickshell.enable = true;
    #programs.eww.enable = true;
    programs.swayimg.enable = true;
    programs.firefox = {
        enable = true;
        #nativeMessagingHosts = [
            #pkgs.keepassxc
        #];
    };
    programs.keepassxc = {
        enable = true;
        #settings = {
            #Browser.UpdateBinaryPath = false;
        #};
    };


#    services.swayidle = {
#        enable = true;
#        timeouts = [
#            {
#                timeout = 180;
#                command = "/run/current-system/sw/bin/mmsg dispatch sleep_monitor,HDMI-A-1";
#                resumeCommand = "/run/current-system/sw/bin/mmsg dispatch wakeup_monitor,HDMI-A-1";
#            }
#        ];
#    };
#

    # Notifications
    services.mako = {
        enable = true;
        settings = {
            default-timeout = 5000;
            font = "Noto Sans 12";
            margin = "44,4,0,0";
            markup = true;
        };
    };

    gtk = {
        enable = true;
        gtk3.extraCss = ''
            .window-frame,
            decoration {
                border-radius: 0;
            }
        '';

        gtk3.extraConfig = {
            gtk-application-prefer-dark-theme = 1;
        };

        gtk4.extraCss = ''
            window,
            window.background,
            decoration {
                border-radius: 0;
            }
        '';

        gtk4.extraConfig = {
            gtk-application-prefer-dark-theme = 1;
        };

        iconTheme = {
            package = pkgs.colloid-icon-theme;
            name = "Colloid-Dark";
        };
    };

    home.pointerCursor = {
        enable = true;
        gtk.enable = true;
        x11.enable = true;
        package = pkgs.apple-cursor;
        name = "macOS";
        size = 22;
    };

    home.packages = with pkgs; [
        anki
        apostrophe                  # gtk+ based markdown editor
        fastfetch                   # System information display
        dconf                       # GNOME settings database
        glib                        # Core GNOME libraries and utilities
        nerd-fonts.iosevka-term     # Iosevka Term Nerd Font
        nerd-fonts.iosevka          # Iosevka Nerd Font
        gnome-themes-extra          # Additional GTK themes
        btop                        # Interactive system resource monitor
        eza                         # Modern ls replacement
        #kitty
        #wget                        # Download files from URLs
        nvd                         # Show Nix package version diffs
        unstable.neovim
        millisecond
        #xev                         # Inspect X11 keyboard and mouse events
        pipewire.jack               # JACK audio compatibility for PipeWire
        reaperWait                  # launch REAPER after ULN-8 ports exist
        startupChime                # play a startup chime through the ULN-8 if connected
        redshift
        ripgrep                     # Fast recursive text search
        #geany                       # Lightweight graphical text editor
        #clang                      # C/C++ compiler toolchain
        #zig                         # Zig programming language and compiler
        #wev                         # Inspect Wayland keyboard events
        colloid-icon-theme          # Colloid desktop icon theme
        colloid-gtk-theme           # Colloid GTK theme
        apple-cursor                # macOS-style mouse cursor theme
        #emacs
        pavucontrol                 # GUI audio mixer and device selector
        wlsunset                    # Adjust screen color temperature by time
        #grim                        # Take Wayland screenshots
        #slurp                       # Select screen regions on Wayland
        #satty                       # Annotate screenshots
        swaybg                      # Set desktop wallpaper
        swayidle
        #hyprpicker                  # Pick colors from the screen
        unstable.ghostty
        #unstable.reaper                      # Digital audio workstation
        mousepad                    # Lightweight graphical text editor
        #xrdb                        # Manage X11 resource settings
        gedit                       # Graphical text editor
        gcc
        gnupg
        vlc                         # Multimedia player
        libnotify                   # Desktop notification library and tools
        #neovim-remote               # Control Neovim from other processes
        nestopia-ue
        polybar
        nautilus
        thunar                      # File manager
        unzip
        fuzzel                      # Wayland application launcher
        rofi                        # Application launcher and menu
        #wl-clipboard                # Wayland clipboard utilities
        #jq                          # Command-line JSON processor
        scope-tui
        sioyek                      # PDF reader for technical documents
        #drawy                       # Drawing and annotation tool
        #pinta                       # Simple raster image editor
        #anki                        # Flashcard-based learning application
        #openlogi                    # Logitech device configuration utility
        #abcde                       # Rip audio CDs to digital files
        #goldendict-ng               # Dictionary lookup application
        #yt-dlp                      # Download video and audio from websites
        #ffmpeg                      # Audio and video conversion tools
        #dua                         # Interactive disk usage analyzer
        #cliamp                      # Command-line audio player
        imv                         # Lightweight image viewer
        unstable.ollama
        pulseaudio                  # Provides pactl audio control utility
        qpwgraph
        pwvucontrol
        alsa-utils
        #pipewire-control-center     # GUI for PipeWire audio settings
        #woeusb-ng                   # Create Windows installation USB drives
        #mullvad-browser            # Privacy-focused web browser
        wmctrl
        w3m
        wayvnc                      # VNC server for wlroots Wayland compositors
        wineWow64Packages.stable
        wine64Packages.fonts         
        xclip
        xidlehook
        xrandr
        xdotool
        xmessage
        xwininfo

        # KDE Utilities
        kdePackages.discover # Optional: Software center for Flatpaks/firmware updates
        kdePackages.kcalc # Calculator
        kdePackages.kcharselect # Character map
        kdePackages.kclock # Clock app
        kdePackages.kcolorchooser # Color picker
        kdePackages.kolourpaint # Simple paint program
        kdePackages.ksystemlog # System log viewer
        kdePackages.sddm-kcm # SDDM configuration module
        kdiff3 # File/directory comparison tool

# Hardware/System Utilities (Optional)
        kdePackages.isoimagewriter # Write hybrid ISOs to USB
        kdePackages.partitionmanager # Disk and partition management
        hardinfo2 # System benchmarks and hardware info
        wayland-utils # Wayland diagnostic tools
        wl-clipboard # Wayland copy/paste support
        #wdisplays                   # Configuring displays for Wayland compositors
        opencode
        (pkgs.writeShellApplication
         {
             name = "ns";
             runtimeInputs = with pkgs; [
                 fzf
                 nix-search-tv
             ];
             text = builtins.readFile "${pkgs.nix-search-tv.src}/nixpkgs.sh";
         })
    ];
}
