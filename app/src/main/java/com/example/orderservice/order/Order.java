package com.example.orderservice.order;

import java.math.BigDecimal;
import java.time.Instant;

/**
 * Immutable domain model. Serialized to JSON over REST and to the Kafka topic.
 */
public record Order(
        String id,
        String customerId,
        String product,
        BigDecimal amount,
        OrderStatus status,
        Instant createdAt) {
}
