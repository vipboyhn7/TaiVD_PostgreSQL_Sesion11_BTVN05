create database session11;

create schema btvn05;

set search_path to btvn05;

create table customers
(
    customer_id serial primary key,
    name        varchar(100),
    balance     numeric(12, 2) check (balance >= 0) -- rào chắn bảo vệ ví
);

create table products
(
    product_id serial primary key,
    name       varchar(100),
    stock      int,
    price      numeric(10, 2)
);

create table orders
(
    order_id     serial primary key,
    customer_id  int references customers (customer_id),
    total_amount numeric(12, 2),
    created_at   timestamp   default now(),
    status       varchar(20) default 'pending'
);

create table order_items
(
    item_id    serial primary key,
    order_id   int references orders (order_id),
    product_id int references products (product_id),
    quantity   int,
    subtotal   numeric(10, 2)
);

insert into customers (name, balance)
values ('tran thi b', 50000.00);
insert into products (name, stock, price)
values ('sản phẩm 1', 10, 1500.00),
       ('sản phẩm 2', 5, 2000.00),
       ('sản phẩm 3', 8, 3000.00);

--1. Viết Transaction hoàn chỉnh thực hiện toàn bộ quy trình trên với khách hàng "Tran Thi B":
--a. Mua 2 sản phẩm:
--i. product_id = 1, quantity = 1
--ii. product_id = 3, quantity = 2
--b. Nếu trong lúc tạo đơn hàng có lỗi gì xảy ra thì rollback để hủy lệnh tạo mới đơn hàng.
--c. Nếu toàn bộ đơn hàng thành công, cập nhật status = 'COMPLETED' và commit
begin;

insert into orders(customer_id, total_amount)
values (1, 0);

update products
set stock = stock - 1
where product_id = 1;

insert into order_items(order_id, product_id, quantity, subtotal)
values (1, 1, 1, 1 * 1500);

update products
set stock = stock - 2
where product_id = 3;

insert into order_items(order_id, product_id, quantity, subtotal)
values (1, 2, 2, 2 * 3000);

update orders
set total_amount = (select sum(subtotal) from order_items where orders.order_id = 1)
where order_id = 1;

update customers
set balance = balance - 7500
where customer_id = 1
  and balance >= 7500;

update orders
set status = 'completed'
where order_id = 1;

--rollback;
commit;

select *
from orders;

--2. Mô phỏng lỗi thực tế:
--a. Làm cạn tồn kho của một sản phẩm
--b. Chạy lại Transaction và quan sát cách rollback chỉ phần lỗi (không xóa order)

update products
set stock = 0
where product_id = 3;

begin;

-- tạo vỏ đơn hàng mới (sẽ mang id = 2)
insert into orders (customer_id, total_amount)
values (1, 0);

-- 🌟 TẠO ĐIỂM LƯU (CHECKPOINT) TẠI ĐÂY 🌟
savepoint truoc_khi_tru_kho;

-- thử giảm tồn kho sản phẩm 1 (thành công)
update products
set stock = stock - 1
where product_id = 1;
insert into order_items (order_id, product_id, quantity, subtotal)
values (2, 1, 1, 1500.00);

-- thử giảm tồn kho sản phẩm 3 (THẤT BẠI - văng lỗi vì kho đã bằng 0)
update products
set stock = stock - 2
where product_id = 3;
-- hệ thống sẽ báo lỗi: violates check constraint "products_stock_check"

-- lúc này, thay vì gõ "rollback;" để hủy đi toàn bộ khiến đơn hàng số 2 bay màu,
-- ta chỉ quay xe về đúng cái điểm lưu trước khi trừ kho:
rollback to savepoint truoc_khi_tru_kho;

-- phép màu xảy ra: các lệnh trừ kho và thêm order_items ở trên bị hủy sạch,
-- NHƯNG lệnh tạo bảng orders ban đầu vẫn sống sót!
-- ta tận dụng vỏ đơn hàng này để ghi nhận trạng thái lỗi:
update orders
set status = 'failed_out_of_stock'
where order_id = 2;

-- chốt sổ giao dịch
commit;

-- c. kiểm tra lại bảng orders: đơn hàng số 2 vẫn tồn tại với trạng thái lỗi!
select *
from orders
order by order_id;