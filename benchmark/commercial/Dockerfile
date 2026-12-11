FROM eclipse-temurin:17-jre AS java
FROM sdk-stripe-release-replay:8.4.28
COPY --from=java /opt/java/openjdk /opt/java/openjdk
ENV PATH="/opt/java/openjdk/bin:$PATH"
