package com.example.orderservice.order;

import org.springframework.stereotype.Repository;

import java.util.Collection;
import java.util.Map;
import java.util.Optional;
import java.util.concurrent.ConcurrentHashMap;

/**
 * In-memory repository (thread-safe). A production service would use a database here;
 * the in-memory store keeps the demo self-contained and horizontally scalable to demo HPA.
 */
@Repository
public class OrderRepository {

    private final Map<String, Order> store = new ConcurrentHashMap<>();

    public Order save(Order order) {
        store.put(order.id(), order);
        return order;
    }

    public Optional<Order> findById(String id) {
        return Optional.ofNullable(store.get(id));
    }

    public Collection<Order> findAll() {
        return store.values();
    }

    public void updateStatus(String id, OrderStatus status) {
        Order current = store.get(id);
        if (current != null) {
            store.put(id, new Order(current.id(), current.customerId(), current.product(),
                    current.amount(), status, current.createdAt()));
        }
    }
}
