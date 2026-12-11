package com.example.orderservice.kafka;

import com.example.orderservice.order.Order;
import com.example.orderservice.order.OrderRepository;
import com.example.orderservice.order.OrderStatus;
import io.micrometer.core.instrument.Counter;
import io.micrometer.core.instrument.MeterRegistry;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.kafka.annotation.KafkaListener;
import org.springframework.stereotype.Component;
import org.springframework.transaction.annotation.Transactional;

@Component
public class OrderEventConsumer {

    private static final Logger log = LoggerFactory.getLogger(OrderEventConsumer.class);

    private final OrderRepository repository;
    private final Counter consumedCounter;

    public OrderEventConsumer(OrderRepository repository, MeterRegistry meterRegistry) {
        this.repository = repository;
        this.consumedCounter = Counter.builder("orders.consumed.total")
                .description("Total number of order events consumed from Kafka")
                .register(meterRegistry);
    }

    @KafkaListener(topics = OrderEventProducer.ORDERS_TOPIC, groupId = "${spring.kafka.consumer.group-id}")
    @Transactional
    public void onOrder(Order order) {
        consumedCounter.increment();
        repository.findById(order.id()).ifPresent(entity -> {
            entity.setStatus(OrderStatus.PROCESSED);
            repository.save(entity);
        });
        log.info("Consumed order {} -> status {}", order.id(), OrderStatus.PROCESSED);
    }
}
