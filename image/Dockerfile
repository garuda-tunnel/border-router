# border_router egress-setup image: minimal Alpine with the routing tools the
# entrypoint needs (iproute2 for ip rule/route, nftables for masquerade).
# FROM must be fully qualified: the release build pulls through an isolated
# registry login.
FROM docker.io/library/alpine:3.24

RUN apk add --no-cache iproute2 nftables

COPY entrypoint.sh /usr/local/bin/entrypoint.sh
RUN chmod +x /usr/local/bin/entrypoint.sh

ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]
