default_host := `hostname`

[doc("Build only — no activation")]
[group("NixOS")]
build host=default_host:
    nh os build -H {{ host }}

[doc("Rebuild and switch")]
[group("NixOS")]
switch host=default_host:
    nh os switch -H {{ host }}

[doc("Update flake inputs and switch")]
[group("NixOS")]
update host=default_host:
    nh os switch -H {{ host }} --update

[doc("Garbage collect old generations (keeps last 7 days)")]
[group("NixOS")]
clean:
    nh clean all --keep 5 --keep-since 7d

[doc("List all generations")]
[group("NixOS")]
list-gen:
    nixos-rebuild list-generations --flake .

[doc("Push repo and rebuild rpi5 remotely over SSH")]
[group("NixOS")]
deploy-rpi5 target="rpi5":
    @gum style --foreground 212 --bold "→ Pushing /etc/nixos to origin..."
    git push
    @gum style --foreground 117 --bold "→ Pulling & switching on {{ target }}..."
    ssh -t {{ target }} "cd /etc/nixos && git pull --ff-only && just switch"
