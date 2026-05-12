drop database if exists mini_social_network;
create database mini_social_network;
use mini_social_network;

create table users (
    user_id int primary key auto_increment,
    username varchar(50) unique not null,
    password varchar(255) not null,
    email varchar(100) unique not null,
    created_at datetime default current_timestamp
) engine=innodb;

create table posts (
    post_id int primary key auto_increment,
    user_id int not null,
    content text not null,
    like_count int default 0,
    comment_count int default 0,
    created_at datetime default current_timestamp,
    foreign key (user_id) references users(user_id)
) engine=innodb;

create table comments (
    comment_id int primary key auto_increment,
    post_id int not null,
    user_id int not null,
    content text not null,
    created_at datetime default current_timestamp,
    foreign key (post_id) references posts(post_id) on delete cascade,
    foreign key (user_id) references users(user_id)
) engine=innodb;

create table likes (
    like_id int primary key auto_increment,
    user_id int not null,
    post_id int not null,
    created_at datetime default current_timestamp,
    unique key uq_like(user_id,post_id),
    foreign key (user_id) references users(user_id),
    foreign key (post_id) references posts(post_id) on delete cascade
) engine=innodb;

create table friends (
    friendship_id int primary key auto_increment,
    user_id int not null,
    friend_id int not null,
    status varchar(20) default 'pending',
    created_at datetime default current_timestamp,
    check (status in ('pending','accepted')),
    check (user_id <> friend_id),
    foreign key (user_id) references users(user_id),
    foreign key (friend_id) references users(user_id)
) engine=innodb;

create unique index uq_friend_pair
on friends(
    (least(user_id,friend_id)),
    (greatest(user_id,friend_id))
);

create table post_logs (
    log_id int primary key auto_increment,
    post_id int,
    post_content text,
    deleted_at datetime default current_timestamp
) engine=innodb;

insert into users(username,password,email) values
('alice','123456','alice@gmail.com'),
('bob','123456','bob@gmail.com'),
('charlie','123456','charlie@gmail.com');

insert into posts(user_id,content) values
(1,'hello from alice'),
(2,'learning mysql trigger'),
(3,'database project');

insert into comments(post_id,user_id,content) values
(1,2,'nice post'),
(1,3,'good'),
(2,1,'keep going');

insert into likes(user_id,post_id) values
(2,1),
(3,1),
(1,2);

insert into friends(user_id,friend_id,status) values
(1,2,'accepted'),
(1,3,'pending');

delimiter \\

create procedure sp_register_user(
    in p_username varchar(50),
    in p_email varchar(100),
    in p_password varchar(50)
)
begin

    if exists (
        select 1
        from users
        where username = p_username
    )
    then
        signal sqlstate '45000'
        set message_text = 'ten dang nhap da ton tai';

    elseif exists (
        select 1
        from users
        where email = p_email
    )
    then
        signal sqlstate '45000'
        set message_text = 'email da ton tai';

    else

        insert into users(username,email,password)
        values(
            p_username,
            p_email,
            sha2(p_password,256)
        );

    end if;

end \\

delimiter ;

delimiter \\

create procedure sp_add_post(
    in p_user_id int,
    in p_content text
)
begin

    if not exists(
        select 1
        from users
        where user_id = p_user_id
    )
    then

        signal sqlstate '45000'
        set message_text = 'user khong ton tai';

    else

        insert into posts(user_id,content)
        values(p_user_id,p_content);

    end if;

end \\

delimiter ;

delimiter \\

create procedure sp_send_friend_request(
    in p_user_id int,
    in p_friend_id int
)
begin

    if p_user_id = p_friend_id then

        signal sqlstate '45000'
        set message_text = 'khong the ket ban voi chinh minh';

    elseif exists(
        select 1
        from friends
        where least(user_id,friend_id) = least(p_user_id,p_friend_id)
        and greatest(user_id,friend_id) = greatest(p_user_id,p_friend_id)
    )
    then

        signal sqlstate '45000'
        set message_text = 'da ton tai moi quan he';

    else

        insert into friends(user_id,friend_id,status)
        values(p_user_id,p_friend_id,'pending');

    end if;

end \\

delimiter ;

delimiter \\

create procedure sp_accept_friend(
    in p_user_id int,
    in p_friend_id int
)
begin

    update friends
    set status = 'accepted'
    where user_id = p_user_id
    and friend_id = p_friend_id;

    if row_count() = 0 then

        signal sqlstate '45000'
        set message_text = 'khong tim thay loi moi ket ban';

    end if;

end \\

delimiter ;

delimiter \\

create procedure sp_unfriend(
    in p_user_id int,
    in p_friend_id int
)
begin

    delete from friends
    where least(user_id,friend_id) = least(p_user_id,p_friend_id)
    and greatest(user_id,friend_id) = greatest(p_user_id,p_friend_id);

end \\

delimiter ;

delimiter \\

create procedure sp_user_activity(
    in p_user_id int
)
begin

    select
        u.user_id,
        u.username,
        count(distinct p.post_id) as total_posts,
        coalesce(sum(p.like_count),0) as total_likes,
        coalesce(sum(p.comment_count),0) as total_comments
    from users u
    left join posts p
    on u.user_id = p.user_id
    where u.user_id = p_user_id
    group by u.user_id,u.username;

end \\

delimiter ;

delimiter \\

create procedure sp_suggest_friends(
    in p_user_id int
)
begin

    with my_friends as (
        select
            case
                when user_id = p_user_id then friend_id
                else user_id
            end as friend_user
        from friends
        where (user_id = p_user_id or friend_id = p_user_id)
        and status = 'accepted'
    ),

    mutuals as (
        select
            case
                when f.user_id = mf.friend_user then f.friend_id
                else f.user_id
            end as suggested_user
        from friends f
        join my_friends mf
        on f.user_id = mf.friend_user
        or f.friend_id = mf.friend_user
        where f.status = 'accepted'
    )

    select distinct
        u.user_id,
        u.username
    from mutuals m
    join users u
    on u.user_id = m.suggested_user
    where u.user_id <> p_user_id
    and u.user_id not in (
        select friend_user
        from my_friends
    );

end \\

delimiter ;

delimiter \\

create procedure sp_delete_post(
    in p_post_id int,
    in p_user_id int
)
begin

    start transaction;

    if not exists(
        select 1
        from posts
        where post_id = p_post_id
        and user_id = p_user_id
    )
    then

        rollback;

        signal sqlstate '45000'
        set message_text = 'khong tim thay bai viet';

    else

        delete from posts
        where post_id = p_post_id
        and user_id = p_user_id;

        commit;

    end if;

end \\

delimiter ;

delimiter \\

create procedure sp_delete_user(
    in p_user_id int
)
begin

    declare exit handler for sqlexception
    begin
        rollback;
    end;

    start transaction;

    delete from likes
    where user_id = p_user_id;

    delete from comments
    where user_id = p_user_id;

    delete from friends
    where user_id = p_user_id
    or friend_id = p_user_id;

    delete from posts
    where user_id = p_user_id;

    delete from users
    where user_id = p_user_id;

    commit;

end \\

delimiter ;

delimiter \\

create trigger tg_after_like_insert
after insert
on likes
for each row
begin

    update posts
    set like_count = like_count + 1
    where post_id = new.post_id;

end \\

delimiter ;

delimiter \\

create trigger tg_after_like_delete
after delete
on likes
for each row
begin

    update posts
    set like_count = greatest(like_count - 1,0)
    where post_id = old.post_id;

end \\

delimiter ;

delimiter \\

create trigger tg_after_comment_insert
after insert
on comments
for each row
begin

    update posts
    set comment_count = comment_count + 1
    where post_id = new.post_id;

end \\

delimiter ;

delimiter \\

create trigger tg_after_comment_delete
after delete
on comments
for each row
begin

    update posts
    set comment_count = greatest(comment_count - 1,0)
    where post_id = old.post_id;

end \\

delimiter ;

delimiter \\

create trigger tg_before_post_delete
before delete
on posts
for each row
begin

    insert into post_logs(post_id,post_content)
    values(old.post_id,old.content);

end \\

delimiter ;

create view vw_user_profile as
select
    u.user_id,
    u.username,
    u.email,
    count(distinct p.post_id) as total_posts,
    coalesce(sum(p.like_count),0) as total_likes,
    coalesce(sum(p.comment_count),0) as total_comments
from users u
left join posts p
on u.user_id = p.user_id
group by
    u.user_id,
    u.username,
    u.email;

create fulltext index idx_post_content
on posts(content);

select *
from vw_user_profile;

select *
from posts
where match(content)
against('mysql');

call sp_register_user(
    'david',
    'david@gmail.com',
    '123456'
);

call sp_add_post(
    1,
    'new post from alice'
);

call sp_send_friend_request(
    2,
    3
);

call sp_accept_friend(
    1,
    3
);

call sp_user_activity(1);

call sp_suggest_friends(1);

call sp_delete_post(
    1,
    1
);

call sp_delete_user(3);

select * from users;
select * from posts;
select * from comments;
select * from likes;
select * from friends;
select * from post_logs;