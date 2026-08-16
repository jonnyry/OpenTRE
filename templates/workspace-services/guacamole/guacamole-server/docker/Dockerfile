# ==============================================================================
# MAVEN IMAGE: build guacamole-auth-azure plugin
# ==============================================================================

FROM maven:3.9-eclipse-temurin-17-alpine AS client_build

COPY ./guacamole-auth-azure/pom.xml /pom.xml

RUN mvn package -Dmaven.test.skip

COPY ./guacamole-auth-azure/src /src
COPY ./docker/maven_package_and_exit_succesfully.sh /tmp/
RUN bash /tmp/maven_package_and_exit_succesfully.sh

# ==============================================================================
# SCRATCH IMAGE: copy test results to a separate layer for later use
# ==============================================================================

FROM scratch AS test-results
COPY --from=client_build /target/surefire-reports/* /

# ==============================================================================
# GUACD IMAGE: build the runtime image
# ==============================================================================

FROM guacamole/guacd:1.6.0

# ------------------------------------------------------------------------------
# set versions
# ------------------------------------------------------------------------------

ARG GUACAMOLE_AZURE_VERSION="0.5.0"
ARG GUACAMOLE_VER="1.6.0"
ARG OAUTH2_PROXY_VER="7.13.0"
ARG APP_INSIGHTS_AGENT_VER="3.7.4"
ARG TOMCAT_VER="9.0.111"

# ------------------------------------------------------------------------------
# switch to root user
# ------------------------------------------------------------------------------

# hadolint ignore=DL3066
USER root

# ------------------------------------------------------------------------------
# install system packages
# ------------------------------------------------------------------------------

# hadolint ignore=DL3018
RUN apk add --update --no-cache \
    wget \
    openjdk17-jre \
    tini \
    bash

# ------------------------------------------------------------------------------
# add guac user
# ------------------------------------------------------------------------------

RUN addgroup -S guac \
    && adduser -S -G guac -h /home/guacsvc guacsvc

# ------------------------------------------------------------------------------
# set environment paths
# ------------------------------------------------------------------------------

ENV CATALINA_BASE=/usr/share/tomcat9/
ENV GUACAMOLE_HOME=/guacamole/
ENV GUACAMOLE_LIB="${GUACAMOLE_HOME}/lib/"
ENV CLASSPATH=${GUACAMOLE_LIB}
ENV OAUTH2_PROXY_HOME=/etc/oauth2-proxy

# ------------------------------------------------------------------------------
# create directories
# ------------------------------------------------------------------------------

RUN mkdir -p "$GUACAMOLE_HOME" "$GUACAMOLE_LIB" /guac-transfer "$OAUTH2_PROXY_HOME"

# ------------------------------------------------------------------------------
# download and install tomcat, guacamole, oauth2-proxy, and appinsights-agent
# ------------------------------------------------------------------------------

RUN wget -O tomcat.tar.gz "https://archive.apache.org/dist/tomcat/tomcat-9/v${TOMCAT_VER}/bin/apache-tomcat-${TOMCAT_VER}.tar.gz" --progress=dot:mega \
    && tar xzf tomcat.tar.gz \
    && rm -f tomcat.tar.gz \
    && mv "apache-tomcat-${TOMCAT_VER}/" "$CATALINA_BASE"

RUN wget -O "${GUACAMOLE_HOME}/guacamole.war" "http://apache.org/dyn/closer.cgi?action=download&filename=guacamole/${GUACAMOLE_VER}/binary/guacamole-${GUACAMOLE_VER}.war" --progress=dot:mega

RUN wget -O oauth2-proxy.tar.gz "https://github.com/oauth2-proxy/oauth2-proxy/releases/download/v${OAUTH2_PROXY_VER}/oauth2-proxy-v${OAUTH2_PROXY_VER}.linux-amd64.tar.gz" --progress=dot:mega \
    && tar zxpf oauth2-proxy.tar.gz -C "$OAUTH2_PROXY_HOME" --strip-components=1 \
    && rm -f oauth2-proxy.tar.gz

RUN wget -O "/tmp/applicationinsights-agent.jar" "https://github.com/microsoft/ApplicationInsights-Java/releases/download/${APP_INSIGHTS_AGENT_VER}/applicationinsights-agent-${APP_INSIGHTS_AGENT_VER}.jar" --progress=dot:mega

# ------------------------------------------------------------------------------
# configure tomcat
# ------------------------------------------------------------------------------

RUN sed -i "s#port=\"8080\"#port=\"8080\" maxHttpHeaderSize=\"65536\"#" "$CATALINA_BASE/conf/server.xml" \
    && sed -i "s#unpackWARs=\"true\" autoDeploy=\"true\">#><Context path=\"guacamole\" docBase=\"${GUACAMOLE_HOME}guacamole.war\"/>#" "$CATALINA_BASE/conf/server.xml"

# ------------------------------------------------------------------------------
# copy in files
# ------------------------------------------------------------------------------

COPY ./docker/guacamole/ ${GUACAMOLE_HOME}
COPY ./docker/start-guacamole.sh /usr/local/bin/start-guacamole.sh

COPY --from=client_build /target/lib/* "${GUACAMOLE_LIB}"
COPY --from=client_build "/target/guacamole-auth-tre-${GUACAMOLE_AZURE_VERSION}.jar" "${GUACAMOLE_HOME}/extensions/"

COPY ./docker/index.jsp "$CATALINA_BASE"/webapps/ROOT/index.jsp

# ------------------------------------------------------------------------------
# set permissions
# ------------------------------------------------------------------------------

RUN chown -R guacsvc:guac "$GUACAMOLE_HOME" "$GUACAMOLE_LIB" /usr/share/tomcat9 /guac-transfer "$OAUTH2_PROXY_HOME" /tmp/applicationinsights-agent.jar

# ------------------------------------------------------------------------------
# set runtime config
# ------------------------------------------------------------------------------

ENTRYPOINT [ "/sbin/tini", "--", "/usr/local/bin/start-guacamole.sh" ]

EXPOSE 80

# hadolint ignore=DL3066
USER guacsvc
