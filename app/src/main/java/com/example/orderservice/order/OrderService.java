package com.example.orderservice.order;

import com.example.orderservice.kafka.OrderEventProducer;
import org.springframework.stereotype.Service;

import java.time.Instant;
import java.util.Collection;
import java.util.Optional;
import java.util.UUID;

@Service
public class OrderService {

    private final OrderRepository repository;
    private final OrderEventProducer publisher;

    public OrderService(OrderRepository repository, OrderEventProducer publisher) {
        this.repository = repository;
        this.publisher = publisher;
    }

    public Order create(CreateOrderRequest request) {
        Order order = new Order(
                UUID.randomUUID().toString(),
                request.customerId(),
                request.product(),
                request.amount(),
                OrderStatus.PENDING,
                Instant.now());
        // Persist first (save commits in its own transaction) and only then publish the
        // event, so a consumer can never process an order before its row is committed.
        repository.save(new OrderEntity(order));
        publisher.publish(order);
        return order;
    }

    public Optional<Order> get(String id) {
        return repository.findById(id).map(OrderEntity::toOrder);
    }

    public Collection<Order> list() {
        return repository.findAll().stream().map(OrderEntity::toOrder).toList();
    }
}
