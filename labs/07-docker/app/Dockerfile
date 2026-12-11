# A tiny custom image on top of podinfo (a small Go web app made for demos).
# Changing anything in this folder changes the build trigger in main.tf -> Terraform rebuilds.
FROM ghcr.io/stefanprodan/podinfo:6.14.1

ENV PODINFO_UI_MESSAGE="Built and run by Terraform's Docker provider"
ENV PODINFO_UI_COLOR="#5c4ee5"
