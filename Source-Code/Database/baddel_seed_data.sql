--
-- PostgreSQL database dump
--

\restrict QmrxZAkIAeQyo0bkr1hg0i8cZqUbkD3ovhQaZ064JM6JjfZdgRbgImFuD2uGlBp

-- Dumped from database version 17.12
-- Dumped by pg_dump version 17.12

SET statement_timeout = 0;
SET lock_timeout = 0;
SET idle_in_transaction_session_timeout = 0;
SET transaction_timeout = 0;
SET client_encoding = 'UTF8';
SET standard_conforming_strings = on;
SELECT pg_catalog.set_config('search_path', '', false);
SET check_function_bodies = false;
SET xmloption = content;
SET client_min_messages = warning;
SET row_security = off;

--
-- Data for Name: categories; Type: TABLE DATA; Schema: public; Owner: -
--

INSERT INTO public.categories (category_id, category_name) VALUES (1, 'Chairs');
INSERT INTO public.categories (category_id, category_name) VALUES (2, 'Sofas');
INSERT INTO public.categories (category_id, category_name) VALUES (3, 'Tables');
INSERT INTO public.categories (category_id, category_name) VALUES (4, 'Beds');
INSERT INTO public.categories (category_id, category_name) VALUES (5, 'Cabinets');
INSERT INTO public.categories (category_id, category_name) VALUES (6, 'Desks');
INSERT INTO public.categories (category_id, category_name) VALUES (7, 'Other');


--
-- Data for Name: rewards; Type: TABLE DATA; Schema: public; Owner: -
--

INSERT INTO public.rewards (reward_id, title, description, discount_percentage, points_required, is_active, created_at, updated_at, reward_type, store_name, voucher_value_sar, validity_days, is_demo) VALUES (18, 'Amazon 10% Voucher', 'Demo voucher only.', 10, 100, true, '2026-12-11 03:43:53.845291+03', '2026-12-13 03:01:13.684227+03', 'percentage', NULL, NULL, NULL, false);
INSERT INTO public.rewards (reward_id, title, description, discount_percentage, points_required, is_active, created_at, updated_at, reward_type, store_name, voucher_value_sar, validity_days, is_demo) VALUES (25, '25 SAR Demo Voucher', 'Exchange your Baddel reward points for a 25 SAR demo voucher at Baddel Living. This voucher is for demonstration only and cannot be used at real stores.', NULL, 500, false, '2026-12-13 02:17:21.7118+03', '2026-12-13 05:22:11.810238+03', 'sar_voucher', 'Baddel Living', 25, 30, true);
INSERT INTO public.rewards (reward_id, title, description, discount_percentage, points_required, is_active, created_at, updated_at, reward_type, store_name, voucher_value_sar, validity_days, is_demo) VALUES (24, '15 SAR Demo Voucher', 'Exchange your Baddel reward points for a 15 SAR demo voucher at Baddel Living. This voucher is for demonstration only and cannot be used at real stores.', NULL, 300, false, '2026-12-13 02:17:21.7118+03', '2026-12-13 05:22:17.735749+03', 'sar_voucher', 'Baddel Living', 15, 30, true);
INSERT INTO public.rewards (reward_id, title, description, discount_percentage, points_required, is_active, created_at, updated_at, reward_type, store_name, voucher_value_sar, validity_days, is_demo) VALUES (20, 'SHEIN 30% Voucher', 'Demo voucher only. Not redeemable at the actual store.', 30, 300, true, '2026-12-11 03:43:53.862482+03', '2026-12-11 03:47:38.046922+03', 'percentage', NULL, NULL, NULL, false);
INSERT INTO public.rewards (reward_id, title, description, discount_percentage, points_required, is_active, created_at, updated_at, reward_type, store_name, voucher_value_sar, validity_days, is_demo) VALUES (21, 'noon 50% Voucher', 'Demo voucher only. Not redeemable at the actual store.', 50, 500, true, '2026-12-11 03:43:53.863793+03', '2026-12-11 03:47:38.048209+03', 'percentage', NULL, NULL, NULL, false);
INSERT INTO public.rewards (reward_id, title, description, discount_percentage, points_required, is_active, created_at, updated_at, reward_type, store_name, voucher_value_sar, validity_days, is_demo) VALUES (23, '10 SAR Demo Voucher', 'Exchange your Baddel reward points for a 10 SAR demo voucher at Baddel Home. This voucher is for demonstration only and cannot be used at real stores.', NULL, 200, true, '2026-12-13 02:17:21.7118+03', '2026-12-13 02:17:21.7118+03', 'sar_voucher', 'Baddel Home', 10, 30, true);
INSERT INTO public.rewards (reward_id, title, description, discount_percentage, points_required, is_active, created_at, updated_at, reward_type, store_name, voucher_value_sar, validity_days, is_demo) VALUES (22, '5 SAR Demo Voucher', 'Exchange your Baddel reward points for a 5 SAR demo voucher at Baddel Home. This voucher is for demonstration only and cannot be used at real stores.', NULL, 100, false, '2026-12-13 02:17:21.7118+03', '2026-12-13 03:00:35.746999+03', 'sar_voucher', 'Baddel Home', 5, 30, true);
INSERT INTO public.rewards (reward_id, title, description, discount_percentage, points_required, is_active, created_at, updated_at, reward_type, store_name, voucher_value_sar, validity_days, is_demo) VALUES (26, '50 SAR Ninja Voucher', NULL, NULL, 1000, true, '2026-12-13 02:17:21.7118+03', '2026-12-13 05:22:22.418633+03', 'sar_voucher', 'Baddel Furniture', 50, 30, true);
INSERT INTO public.rewards (reward_id, title, description, discount_percentage, points_required, is_active, created_at, updated_at, reward_type, store_name, voucher_value_sar, validity_days, is_demo) VALUES (19, 'IKEA 20% Voucher', 'Demo voucher only. Not redeemable at the actual store.', 20, 200, true, '2026-12-11 03:43:53.860539+03', '2026-12-13 05:22:41.568541+03', 'percentage', NULL, NULL, NULL, true);
INSERT INTO public.rewards (reward_id, title, description, discount_percentage, points_required, is_active, created_at, updated_at, reward_type, store_name, voucher_value_sar, validity_days, is_demo) VALUES (27, 'IKEA 100 SAR Voucher', NULL, NULL, 2000, false, '2026-12-13 02:17:21.7118+03', '2026-12-13 05:23:29.396362+03', 'sar_voucher', 'Baddel Furniture', 100, 30, true);
INSERT INTO public.rewards (reward_id, title, description, discount_percentage, points_required, is_active, created_at, updated_at, reward_type, store_name, voucher_value_sar, validity_days, is_demo) VALUES (28, 'IKEA 20% Voucher', NULL, 20, 200, true, '2026-12-13 05:23:12.925555+03', '2026-12-13 06:13:18.293139+03', 'percentage', NULL, NULL, NULL, true);


--
-- Name: categories_category_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.categories_category_id_seq', 7, true);


--
-- Name: rewards_reward_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.rewards_reward_id_seq', 28, true);


--
-- PostgreSQL database dump complete
--

\unrestrict QmrxZAkIAeQyo0bkr1hg0i8cZqUbkD3ovhQaZ064JM6JjfZdgRbgImFuD2uGlBp

