--
-- PostgreSQL database dump
--

\restrict ckLRx9xgDadjfbuAjaMnkgCvrwv9dAz8xUsnYhMxgqPPtrjbu3ulkB3g6J7zuXI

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

SET default_tablespace = '';

SET default_table_access_method = heap;

--
-- Name: ai_results; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.ai_results (
    result_id integer NOT NULL,
    furniture_id integer NOT NULL,
    detected_type character varying(100),
    confidence numeric(5,4),
    condition character varying(50),
    damage_description text,
    estimated_points_min integer,
    estimated_points_max integer,
    analyzed_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP,
    original_response jsonb,
    damage_evidence_score numeric,
    sofa_seats_estimate integer,
    manual_review_required boolean,
    review_reasons jsonb,
    CONSTRAINT ai_results_check CHECK ((estimated_points_max >= estimated_points_min)),
    CONSTRAINT ai_results_confidence_check CHECK (((confidence >= (0)::numeric) AND (confidence <= (1)::numeric))),
    CONSTRAINT ai_results_estimated_points_min_check CHECK ((estimated_points_min >= 0))
);


--
-- Name: ai_results_result_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.ai_results_result_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: ai_results_result_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.ai_results_result_id_seq OWNED BY public.ai_results.result_id;


--
-- Name: assessment_review_images; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.assessment_review_images (
    review_image_id integer NOT NULL,
    review_id integer NOT NULL,
    original_image_id integer NOT NULL,
    google_drive_file_id text NOT NULL,
    uploaded_at timestamp with time zone,
    archived_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL
);


--
-- Name: assessment_review_images_review_image_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.assessment_review_images_review_image_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: assessment_review_images_review_image_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.assessment_review_images_review_image_id_seq OWNED BY public.assessment_review_images.review_image_id;


--
-- Name: assessment_reviews; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.assessment_reviews (
    review_id integer NOT NULL,
    furniture_id integer NOT NULL,
    ai_result_id integer NOT NULL,
    original_ai_response jsonb NOT NULL,
    ai_condition character varying(20) NOT NULL,
    review_reasons jsonb DEFAULT '[]'::jsonb NOT NULL,
    status character varying(30) DEFAULT 'pending'::character varying NOT NULL,
    final_condition character varying(20),
    admin_id integer,
    admin_message text,
    created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    reviewed_at timestamp with time zone,
    CONSTRAINT assessment_reviews_ai_condition_check CHECK (((ai_condition)::text = ANY ((ARRAY['Good'::character varying, 'Damaged'::character varying, 'Uncertain'::character varying])::text[]))),
    CONSTRAINT assessment_reviews_check CHECK (((((status)::text = 'pending'::text) AND (admin_id IS NULL) AND (reviewed_at IS NULL) AND (final_condition IS NULL)) OR (((status)::text <> 'pending'::text) AND (admin_id IS NOT NULL) AND (reviewed_at IS NOT NULL) AND ((((status)::text = 'approved_good'::text) AND (NOT ((final_condition)::text IS DISTINCT FROM 'Good'::text))) OR (((status)::text = 'approved_damaged'::text) AND (NOT ((final_condition)::text IS DISTINCT FROM 'Damaged'::text))) OR (((status)::text = ANY ((ARRAY['resubmission_required'::character varying, 'cancelled'::character varying])::text[])) AND (final_condition IS NULL)))))),
    CONSTRAINT assessment_reviews_final_condition_check CHECK (((final_condition)::text = ANY ((ARRAY['Good'::character varying, 'Damaged'::character varying])::text[]))),
    CONSTRAINT assessment_reviews_status_check CHECK (((status)::text = ANY ((ARRAY['pending'::character varying, 'approved_good'::character varying, 'approved_damaged'::character varying, 'resubmission_required'::character varying, 'cancelled'::character varying])::text[])))
);


--
-- Name: assessment_reviews_review_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.assessment_reviews_review_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: assessment_reviews_review_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.assessment_reviews_review_id_seq OWNED BY public.assessment_reviews.review_id;


--
-- Name: categories; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.categories (
    category_id integer NOT NULL,
    category_name character varying(100) NOT NULL
);


--
-- Name: categories_category_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.categories_category_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: categories_category_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.categories_category_id_seq OWNED BY public.categories.category_id;


--
-- Name: collection_requests; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.collection_requests (
    request_id integer NOT NULL,
    furniture_id integer NOT NULL,
    partner_id integer,
    collection_address text NOT NULL,
    scheduled_at timestamp with time zone,
    status character varying(30) DEFAULT 'pending'::character varying NOT NULL,
    verified_by integer,
    verified_at timestamp with time zone,
    created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP,
    collection_method character varying(50) DEFAULT 'Partner Collection'::character varying,
    city character varying(100),
    district character varying(100),
    street text,
    building character varying(100),
    instructions text,
    updated_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP,
    collected_at timestamp with time zone,
    cancellation_reason text,
    cancelled_at timestamp with time zone,
    cancelled_by integer,
    rejection_reason text,
    rejected_at timestamp with time zone,
    rejected_by integer,
    partner_quality character varying(10),
    partner_inspection_notes text,
    partner_inspected_at timestamp with time zone,
    admin_quality character varying(10),
    admin_reward_category character varying(10),
    admin_reward_condition character varying(10),
    admin_reward_sofa_seats integer,
    admin_reward_correction_reason text,
    CONSTRAINT collection_requests_status_check CHECK (((status)::text = ANY ((ARRAY['pending'::character varying, 'accepted'::character varying, 'scheduled'::character varying, 'collected'::character varying, 'verified'::character varying, 'rejected'::character varying, 'cancelled'::character varying])::text[]))),
    CONSTRAINT complete_admin_reward_details CHECK ((((admin_quality IS NULL) AND (admin_reward_category IS NULL) AND (admin_reward_condition IS NULL) AND (admin_reward_sofa_seats IS NULL) AND (admin_reward_correction_reason IS NULL)) OR ((admin_quality IS NOT NULL) AND (admin_reward_category IS NOT NULL) AND (admin_reward_condition IS NOT NULL) AND ((((admin_reward_category)::text = 'sofa'::text) AND (admin_reward_sofa_seats IS NOT NULL)) OR (((admin_reward_category)::text = ANY ((ARRAY['chair'::character varying, 'table'::character varying])::text[])) AND (admin_reward_sofa_seats IS NULL)))))),
    CONSTRAINT complete_partner_inspection CHECK ((((partner_quality IS NULL) AND (partner_inspection_notes IS NULL) AND (partner_inspected_at IS NULL)) OR ((partner_quality IS NOT NULL) AND (partner_inspected_at IS NOT NULL)))),
    CONSTRAINT valid_admin_quality CHECK (((admin_quality IS NULL) OR ((admin_quality)::text = ANY ((ARRAY['poor'::character varying, 'average'::character varying, 'good'::character varying])::text[])))),
    CONSTRAINT valid_admin_reward_category CHECK (((admin_reward_category IS NULL) OR ((admin_reward_category)::text = ANY ((ARRAY['chair'::character varying, 'table'::character varying, 'sofa'::character varying])::text[])))),
    CONSTRAINT valid_admin_reward_condition CHECK (((admin_reward_condition IS NULL) OR ((admin_reward_condition)::text = ANY ((ARRAY['Good'::character varying, 'Damaged'::character varying])::text[])))),
    CONSTRAINT valid_admin_reward_correction CHECK (((admin_reward_correction_reason IS NULL) OR ((char_length(btrim(admin_reward_correction_reason)) >= 1) AND (char_length(btrim(admin_reward_correction_reason)) <= 1000)))),
    CONSTRAINT valid_admin_reward_seats CHECK (((admin_reward_sofa_seats IS NULL) OR ((admin_reward_sofa_seats >= 1) AND (admin_reward_sofa_seats <= 11930464)))),
    CONSTRAINT valid_partner_inspection_notes CHECK (((partner_inspection_notes IS NULL) OR ((char_length(btrim(partner_inspection_notes)) >= 1) AND (char_length(btrim(partner_inspection_notes)) <= 1000)))),
    CONSTRAINT valid_partner_quality CHECK (((partner_quality IS NULL) OR ((partner_quality)::text = ANY ((ARRAY['poor'::character varying, 'average'::character varying, 'good'::character varying])::text[]))))
);


--
-- Name: collection_requests_request_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.collection_requests_request_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: collection_requests_request_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.collection_requests_request_id_seq OWNED BY public.collection_requests.request_id;


--
-- Name: furniture; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.furniture (
    furniture_id integer NOT NULL,
    user_id integer NOT NULL,
    category_id integer,
    title character varying(150),
    description text,
    condition character varying(50),
    status character varying(30) DEFAULT 'draft'::character varying NOT NULL,
    created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP,
    assessment_status character varying(30) DEFAULT 'awaiting_ai'::character varying,
    updated_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT furniture_status_check CHECK (((status)::text = ANY ((ARRAY['draft'::character varying, 'analyzing'::character varying, 'analyzed'::character varying, 'submitted'::character varying, 'collected'::character varying, 'cancelled'::character varying])::text[])))
);


--
-- Name: furniture_furniture_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.furniture_furniture_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: furniture_furniture_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.furniture_furniture_id_seq OWNED BY public.furniture.furniture_id;


--
-- Name: furniture_images; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.furniture_images (
    image_id integer NOT NULL,
    furniture_id integer NOT NULL,
    google_drive_file_id text NOT NULL,
    uploaded_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP
);


--
-- Name: furniture_images_image_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.furniture_images_image_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: furniture_images_image_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.furniture_images_image_id_seq OWNED BY public.furniture_images.image_id;


--
-- Name: notifications; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.notifications (
    notification_id integer NOT NULL,
    user_id integer NOT NULL,
    title character varying(150) NOT NULL,
    message text NOT NULL,
    is_read boolean DEFAULT false NOT NULL,
    created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP,
    notification_type character varying(50),
    collection_request_id integer,
    support_request_id integer,
    assessment_review_id integer
);


--
-- Name: notifications_notification_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.notifications_notification_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: notifications_notification_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.notifications_notification_id_seq OWNED BY public.notifications.notification_id;


--
-- Name: partner_application_history; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.partner_application_history (
    history_id integer NOT NULL,
    partner_id integer NOT NULL,
    admin_id integer,
    action character varying(100) NOT NULL,
    status character varying(30) NOT NULL,
    message text,
    created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP
);


--
-- Name: partner_application_history_history_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.partner_application_history_history_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: partner_application_history_history_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.partner_application_history_history_id_seq OWNED BY public.partner_application_history.history_id;


--
-- Name: partner_categories; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.partner_categories (
    partner_id integer NOT NULL,
    category_id integer NOT NULL
);


--
-- Name: partner_change_requests; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.partner_change_requests (
    change_id integer NOT NULL,
    partner_id integer NOT NULL,
    requested_changes jsonb NOT NULL,
    reason text NOT NULL,
    status character varying(20) DEFAULT 'pending'::character varying NOT NULL,
    admin_response text,
    reviewed_by integer,
    reviewed_at timestamp with time zone,
    created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT partner_change_requests_status_check CHECK (((status)::text = ANY ((ARRAY['pending'::character varying, 'approved'::character varying, 'rejected'::character varying])::text[])))
);


--
-- Name: partner_change_requests_change_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.partner_change_requests_change_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: partner_change_requests_change_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.partner_change_requests_change_id_seq OWNED BY public.partner_change_requests.change_id;


--
-- Name: partner_matches; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.partner_matches (
    match_id integer NOT NULL,
    request_id integer NOT NULL,
    partner_id integer NOT NULL,
    status character varying(20) DEFAULT 'available'::character varying NOT NULL,
    created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT partner_matches_status_check CHECK (((status)::text = ANY ((ARRAY['available'::character varying, 'accepted'::character varying, 'declined'::character varying, 'expired'::character varying])::text[])))
);


--
-- Name: partner_matches_match_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.partner_matches_match_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: partner_matches_match_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.partner_matches_match_id_seq OWNED BY public.partner_matches.match_id;


--
-- Name: partners; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.partners (
    partner_id integer NOT NULL,
    user_id integer NOT NULL,
    company_name character varying(150) NOT NULL,
    commercial_registration character varying(50),
    company_address text,
    city character varying(100),
    description text,
    application_status character varying(20) DEFAULT 'pending'::character varying NOT NULL,
    created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP,
    contact_name character varying(150),
    weekly_capacity integer,
    business_type character varying(100),
    furniture_purpose character varying(100),
    minimum_condition character varying(50),
    transportation text,
    storage text,
    service_area text,
    supporting_link text,
    terms_accepted boolean DEFAULT false,
    terms_acknowledged_at timestamp with time zone,
    agreement_approved boolean DEFAULT false,
    review_message text,
    reviewed_by integer,
    reviewed_at timestamp with time zone,
    updated_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT partners_application_status_check CHECK (((application_status)::text = ANY ((ARRAY['pending'::character varying, 'approved'::character varying, 'rejected'::character varying, 'more_info'::character varying])::text[]))),
    CONSTRAINT partners_weekly_capacity_check CHECK ((weekly_capacity > 0))
);


--
-- Name: partners_partner_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.partners_partner_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: partners_partner_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.partners_partner_id_seq OWNED BY public.partners.partner_id;


--
-- Name: reward_redemptions; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.reward_redemptions (
    redemption_id integer NOT NULL,
    user_id integer NOT NULL,
    reward_id integer NOT NULL,
    transaction_id integer NOT NULL,
    reward_title character varying(150) NOT NULL,
    discount_percentage integer,
    points_spent integer NOT NULL,
    voucher_code character varying(100) NOT NULL,
    redeemed_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    reward_type character varying(20) DEFAULT 'percentage'::character varying NOT NULL,
    store_name character varying(150),
    voucher_value_sar integer,
    expires_at timestamp with time zone,
    voucher_status character varying(20) DEFAULT 'issued'::character varying NOT NULL,
    used_at timestamp with time zone,
    is_demo boolean DEFAULT false NOT NULL,
    CONSTRAINT redemptions_valid_configuration CHECK (((((reward_type)::text = 'percentage'::text) AND (discount_percentage IS NOT NULL) AND (voucher_value_sar IS NULL)) OR (((reward_type)::text = 'sar_voucher'::text) AND (discount_percentage IS NULL) AND (store_name IS NOT NULL) AND ((length(TRIM(BOTH FROM store_name)) >= 1) AND (length(TRIM(BOTH FROM store_name)) <= 150)) AND (voucher_value_sar IS NOT NULL) AND (voucher_value_sar = ANY (ARRAY[5, 10, 15, 25, 50, 100])) AND (points_spent = (voucher_value_sar * 20)) AND (expires_at IS NOT NULL) AND (expires_at > redeemed_at)))),
    CONSTRAINT redemptions_valid_status CHECK (((voucher_status)::text = ANY ((ARRAY['issued'::character varying, 'used'::character varying, 'expired'::character varying])::text[]))),
    CONSTRAINT redemptions_valid_type CHECK (((reward_type)::text = ANY ((ARRAY['percentage'::character varying, 'sar_voucher'::character varying])::text[]))),
    CONSTRAINT redemptions_valid_usage CHECK (((((voucher_status)::text = 'used'::text) AND (used_at IS NOT NULL) AND (used_at >= redeemed_at) AND ((expires_at IS NULL) OR (used_at < expires_at))) OR (((voucher_status)::text = ANY ((ARRAY['issued'::character varying, 'expired'::character varying])::text[])) AND (used_at IS NULL)))),
    CONSTRAINT reward_redemptions_discount_percentage_check CHECK (((discount_percentage >= 1) AND (discount_percentage <= 100))),
    CONSTRAINT reward_redemptions_points_spent_check CHECK ((points_spent > 0))
);


--
-- Name: reward_redemptions_redemption_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.reward_redemptions_redemption_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: reward_redemptions_redemption_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.reward_redemptions_redemption_id_seq OWNED BY public.reward_redemptions.redemption_id;


--
-- Name: reward_transactions; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.reward_transactions (
    transaction_id integer NOT NULL,
    user_id integer NOT NULL,
    request_id integer,
    points integer NOT NULL,
    transaction_type character varying(20) NOT NULL,
    description text,
    created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT reward_transactions_points_check CHECK ((points > 0)),
    CONSTRAINT reward_transactions_transaction_type_check CHECK (((transaction_type)::text = ANY ((ARRAY['earned'::character varying, 'redeemed'::character varying])::text[])))
);


--
-- Name: reward_transactions_transaction_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.reward_transactions_transaction_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: reward_transactions_transaction_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.reward_transactions_transaction_id_seq OWNED BY public.reward_transactions.transaction_id;


--
-- Name: rewards; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.rewards (
    reward_id integer NOT NULL,
    title character varying(150) NOT NULL,
    description text,
    discount_percentage integer,
    points_required integer NOT NULL,
    is_active boolean DEFAULT true NOT NULL,
    created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP,
    updated_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP,
    reward_type character varying(20) DEFAULT 'percentage'::character varying NOT NULL,
    store_name character varying(150),
    voucher_value_sar integer,
    validity_days integer,
    is_demo boolean DEFAULT false NOT NULL,
    CONSTRAINT rewards_discount_percentage_check CHECK (((discount_percentage >= 1) AND (discount_percentage <= 100))),
    CONSTRAINT rewards_points_required_check CHECK ((points_required > 0)),
    CONSTRAINT rewards_valid_configuration CHECK (((((reward_type)::text = 'percentage'::text) AND (discount_percentage IS NOT NULL) AND (voucher_value_sar IS NULL)) OR (((reward_type)::text = 'sar_voucher'::text) AND (discount_percentage IS NULL) AND (store_name IS NOT NULL) AND ((length(TRIM(BOTH FROM store_name)) >= 1) AND (length(TRIM(BOTH FROM store_name)) <= 150)) AND (voucher_value_sar IS NOT NULL) AND (voucher_value_sar = ANY (ARRAY[5, 10, 15, 25, 50, 100])) AND (points_required = (voucher_value_sar * 20)) AND (validity_days IS NOT NULL) AND ((validity_days >= 1) AND (validity_days <= 365))))),
    CONSTRAINT rewards_valid_type CHECK (((reward_type)::text = ANY ((ARRAY['percentage'::character varying, 'sar_voucher'::character varying])::text[])))
);


--
-- Name: rewards_reward_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.rewards_reward_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: rewards_reward_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.rewards_reward_id_seq OWNED BY public.rewards.reward_id;


--
-- Name: support_requests; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.support_requests (
    support_id integer NOT NULL,
    user_id integer NOT NULL,
    subject character varying(150) NOT NULL,
    message text NOT NULL,
    admin_response text,
    status character varying(20) DEFAULT 'pending'::character varying NOT NULL,
    created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP,
    updated_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    responded_by integer,
    responded_at timestamp with time zone,
    CONSTRAINT support_requests_status_check CHECK (((status)::text = ANY ((ARRAY['pending'::character varying, 'in_progress'::character varying, 'resolved'::character varying])::text[])))
);


--
-- Name: support_requests_support_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.support_requests_support_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: support_requests_support_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.support_requests_support_id_seq OWNED BY public.support_requests.support_id;


--
-- Name: user_addresses; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.user_addresses (
    address_id integer NOT NULL,
    user_id integer NOT NULL,
    city character varying(100),
    district character varying(100),
    street text,
    building character varying(100),
    instructions text,
    updated_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP
);


--
-- Name: user_addresses_address_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.user_addresses_address_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: user_addresses_address_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.user_addresses_address_id_seq OWNED BY public.user_addresses.address_id;


--
-- Name: users; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.users (
    user_id integer NOT NULL,
    firebase_uid character varying(128) NOT NULL,
    full_name character varying(150) NOT NULL,
    email character varying(255) NOT NULL,
    phone character varying(20),
    role character varying(20) DEFAULT 'user'::character varying NOT NULL,
    is_active boolean DEFAULT true NOT NULL,
    created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP,
    date_of_birth date,
    gender character varying(30),
    CONSTRAINT users_role_check CHECK (((role)::text = ANY ((ARRAY['user'::character varying, 'partner'::character varying, 'admin'::character varying])::text[])))
);


--
-- Name: users_user_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.users_user_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: users_user_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.users_user_id_seq OWNED BY public.users.user_id;


--
-- Name: ai_results result_id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ai_results ALTER COLUMN result_id SET DEFAULT nextval('public.ai_results_result_id_seq'::regclass);


--
-- Name: assessment_review_images review_image_id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.assessment_review_images ALTER COLUMN review_image_id SET DEFAULT nextval('public.assessment_review_images_review_image_id_seq'::regclass);


--
-- Name: assessment_reviews review_id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.assessment_reviews ALTER COLUMN review_id SET DEFAULT nextval('public.assessment_reviews_review_id_seq'::regclass);


--
-- Name: categories category_id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.categories ALTER COLUMN category_id SET DEFAULT nextval('public.categories_category_id_seq'::regclass);


--
-- Name: collection_requests request_id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.collection_requests ALTER COLUMN request_id SET DEFAULT nextval('public.collection_requests_request_id_seq'::regclass);


--
-- Name: furniture furniture_id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.furniture ALTER COLUMN furniture_id SET DEFAULT nextval('public.furniture_furniture_id_seq'::regclass);


--
-- Name: furniture_images image_id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.furniture_images ALTER COLUMN image_id SET DEFAULT nextval('public.furniture_images_image_id_seq'::regclass);


--
-- Name: notifications notification_id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.notifications ALTER COLUMN notification_id SET DEFAULT nextval('public.notifications_notification_id_seq'::regclass);


--
-- Name: partner_application_history history_id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.partner_application_history ALTER COLUMN history_id SET DEFAULT nextval('public.partner_application_history_history_id_seq'::regclass);


--
-- Name: partner_change_requests change_id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.partner_change_requests ALTER COLUMN change_id SET DEFAULT nextval('public.partner_change_requests_change_id_seq'::regclass);


--
-- Name: partner_matches match_id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.partner_matches ALTER COLUMN match_id SET DEFAULT nextval('public.partner_matches_match_id_seq'::regclass);


--
-- Name: partners partner_id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.partners ALTER COLUMN partner_id SET DEFAULT nextval('public.partners_partner_id_seq'::regclass);


--
-- Name: reward_redemptions redemption_id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.reward_redemptions ALTER COLUMN redemption_id SET DEFAULT nextval('public.reward_redemptions_redemption_id_seq'::regclass);


--
-- Name: reward_transactions transaction_id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.reward_transactions ALTER COLUMN transaction_id SET DEFAULT nextval('public.reward_transactions_transaction_id_seq'::regclass);


--
-- Name: rewards reward_id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rewards ALTER COLUMN reward_id SET DEFAULT nextval('public.rewards_reward_id_seq'::regclass);


--
-- Name: support_requests support_id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.support_requests ALTER COLUMN support_id SET DEFAULT nextval('public.support_requests_support_id_seq'::regclass);


--
-- Name: user_addresses address_id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.user_addresses ALTER COLUMN address_id SET DEFAULT nextval('public.user_addresses_address_id_seq'::regclass);


--
-- Name: users user_id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.users ALTER COLUMN user_id SET DEFAULT nextval('public.users_user_id_seq'::regclass);


--
-- Name: ai_results ai_results_furniture_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ai_results
    ADD CONSTRAINT ai_results_furniture_id_key UNIQUE (furniture_id);


--
-- Name: ai_results ai_results_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ai_results
    ADD CONSTRAINT ai_results_pkey PRIMARY KEY (result_id);


--
-- Name: assessment_review_images assessment_review_images_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.assessment_review_images
    ADD CONSTRAINT assessment_review_images_pkey PRIMARY KEY (review_image_id);


--
-- Name: assessment_review_images assessment_review_images_review_id_google_drive_file_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.assessment_review_images
    ADD CONSTRAINT assessment_review_images_review_id_google_drive_file_id_key UNIQUE (review_id, google_drive_file_id);


--
-- Name: assessment_review_images assessment_review_images_review_id_original_image_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.assessment_review_images
    ADD CONSTRAINT assessment_review_images_review_id_original_image_id_key UNIQUE (review_id, original_image_id);


--
-- Name: assessment_reviews assessment_reviews_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.assessment_reviews
    ADD CONSTRAINT assessment_reviews_pkey PRIMARY KEY (review_id);


--
-- Name: categories categories_category_name_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.categories
    ADD CONSTRAINT categories_category_name_key UNIQUE (category_name);


--
-- Name: categories categories_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.categories
    ADD CONSTRAINT categories_pkey PRIMARY KEY (category_id);


--
-- Name: collection_requests collection_requests_furniture_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.collection_requests
    ADD CONSTRAINT collection_requests_furniture_id_key UNIQUE (furniture_id);


--
-- Name: collection_requests collection_requests_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.collection_requests
    ADD CONSTRAINT collection_requests_pkey PRIMARY KEY (request_id);


--
-- Name: furniture_images furniture_images_google_drive_file_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.furniture_images
    ADD CONSTRAINT furniture_images_google_drive_file_id_key UNIQUE (google_drive_file_id);


--
-- Name: furniture_images furniture_images_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.furniture_images
    ADD CONSTRAINT furniture_images_pkey PRIMARY KEY (image_id);


--
-- Name: furniture furniture_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.furniture
    ADD CONSTRAINT furniture_pkey PRIMARY KEY (furniture_id);


--
-- Name: notifications notifications_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.notifications
    ADD CONSTRAINT notifications_pkey PRIMARY KEY (notification_id);


--
-- Name: partner_application_history partner_application_history_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.partner_application_history
    ADD CONSTRAINT partner_application_history_pkey PRIMARY KEY (history_id);


--
-- Name: partner_categories partner_categories_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.partner_categories
    ADD CONSTRAINT partner_categories_pkey PRIMARY KEY (partner_id, category_id);


--
-- Name: partner_change_requests partner_change_requests_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.partner_change_requests
    ADD CONSTRAINT partner_change_requests_pkey PRIMARY KEY (change_id);


--
-- Name: partner_matches partner_matches_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.partner_matches
    ADD CONSTRAINT partner_matches_pkey PRIMARY KEY (match_id);


--
-- Name: partner_matches partner_matches_request_id_partner_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.partner_matches
    ADD CONSTRAINT partner_matches_request_id_partner_id_key UNIQUE (request_id, partner_id);


--
-- Name: partners partners_commercial_registration_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.partners
    ADD CONSTRAINT partners_commercial_registration_key UNIQUE (commercial_registration);


--
-- Name: partners partners_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.partners
    ADD CONSTRAINT partners_pkey PRIMARY KEY (partner_id);


--
-- Name: partners partners_user_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.partners
    ADD CONSTRAINT partners_user_id_key UNIQUE (user_id);


--
-- Name: reward_redemptions reward_redemptions_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.reward_redemptions
    ADD CONSTRAINT reward_redemptions_pkey PRIMARY KEY (redemption_id);


--
-- Name: reward_redemptions reward_redemptions_transaction_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.reward_redemptions
    ADD CONSTRAINT reward_redemptions_transaction_id_key UNIQUE (transaction_id);


--
-- Name: reward_redemptions reward_redemptions_voucher_code_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.reward_redemptions
    ADD CONSTRAINT reward_redemptions_voucher_code_key UNIQUE (voucher_code);


--
-- Name: reward_transactions reward_transactions_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.reward_transactions
    ADD CONSTRAINT reward_transactions_pkey PRIMARY KEY (transaction_id);


--
-- Name: rewards rewards_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rewards
    ADD CONSTRAINT rewards_pkey PRIMARY KEY (reward_id);


--
-- Name: support_requests support_requests_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.support_requests
    ADD CONSTRAINT support_requests_pkey PRIMARY KEY (support_id);


--
-- Name: user_addresses user_addresses_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.user_addresses
    ADD CONSTRAINT user_addresses_pkey PRIMARY KEY (address_id);


--
-- Name: user_addresses user_addresses_user_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.user_addresses
    ADD CONSTRAINT user_addresses_user_id_key UNIQUE (user_id);


--
-- Name: users users_email_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.users
    ADD CONSTRAINT users_email_key UNIQUE (email);


--
-- Name: users users_firebase_uid_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.users
    ADD CONSTRAINT users_firebase_uid_key UNIQUE (firebase_uid);


--
-- Name: users users_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.users
    ADD CONSTRAINT users_pkey PRIMARY KEY (user_id);


--
-- Name: assessment_review_images_drive_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX assessment_review_images_drive_idx ON public.assessment_review_images USING btree (google_drive_file_id);


--
-- Name: assessment_review_images_review_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX assessment_review_images_review_idx ON public.assessment_review_images USING btree (review_id);


--
-- Name: assessment_reviews_furniture_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX assessment_reviews_furniture_idx ON public.assessment_reviews USING btree (furniture_id);


--
-- Name: assessment_reviews_one_pending; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX assessment_reviews_one_pending ON public.assessment_reviews USING btree (furniture_id) WHERE ((status)::text = 'pending'::text);


--
-- Name: assessment_reviews_status_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX assessment_reviews_status_idx ON public.assessment_reviews USING btree (status, created_at);


--
-- Name: idx_collection_requests_partner_status; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_collection_requests_partner_status ON public.collection_requests USING btree (partner_id, status);


--
-- Name: idx_notifications_user_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_notifications_user_id ON public.notifications USING btree (user_id);


--
-- Name: idx_partner_matches_partner_status; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_partner_matches_partner_status ON public.partner_matches USING btree (partner_id, status);


--
-- Name: idx_pending_collection_requests; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_pending_collection_requests ON public.collection_requests USING btree (request_id) WHERE (((status)::text = 'pending'::text) AND (partner_id IS NULL));


--
-- Name: idx_reward_redemptions_user_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_reward_redemptions_user_id ON public.reward_redemptions USING btree (user_id);


--
-- Name: idx_reward_transactions_user_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_reward_transactions_user_id ON public.reward_transactions USING btree (user_id);


--
-- Name: idx_support_requests_status; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_support_requests_status ON public.support_requests USING btree (status);


--
-- Name: idx_support_requests_user_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_support_requests_user_id ON public.support_requests USING btree (user_id);


--
-- Name: notifications_assessment_review_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX notifications_assessment_review_idx ON public.notifications USING btree (assessment_review_id);


--
-- Name: unique_accepted_match; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX unique_accepted_match ON public.partner_matches USING btree (request_id) WHERE ((status)::text = 'accepted'::text);


--
-- Name: unique_collection_reward; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX unique_collection_reward ON public.reward_transactions USING btree (request_id) WHERE (((transaction_type)::text = 'earned'::text) AND (request_id IS NOT NULL));


--
-- Name: unique_pending_partner_change_request; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX unique_pending_partner_change_request ON public.partner_change_requests USING btree (partner_id) WHERE ((status)::text = 'pending'::text);


--
-- Name: ai_results ai_results_furniture_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ai_results
    ADD CONSTRAINT ai_results_furniture_id_fkey FOREIGN KEY (furniture_id) REFERENCES public.furniture(furniture_id);


--
-- Name: assessment_review_images assessment_review_images_review_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.assessment_review_images
    ADD CONSTRAINT assessment_review_images_review_id_fkey FOREIGN KEY (review_id) REFERENCES public.assessment_reviews(review_id);


--
-- Name: assessment_reviews assessment_reviews_admin_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.assessment_reviews
    ADD CONSTRAINT assessment_reviews_admin_id_fkey FOREIGN KEY (admin_id) REFERENCES public.users(user_id);


--
-- Name: assessment_reviews assessment_reviews_ai_result_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.assessment_reviews
    ADD CONSTRAINT assessment_reviews_ai_result_id_fkey FOREIGN KEY (ai_result_id) REFERENCES public.ai_results(result_id);


--
-- Name: assessment_reviews assessment_reviews_furniture_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.assessment_reviews
    ADD CONSTRAINT assessment_reviews_furniture_id_fkey FOREIGN KEY (furniture_id) REFERENCES public.furniture(furniture_id);


--
-- Name: collection_requests collection_requests_cancelled_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.collection_requests
    ADD CONSTRAINT collection_requests_cancelled_by_fkey FOREIGN KEY (cancelled_by) REFERENCES public.users(user_id);


--
-- Name: collection_requests collection_requests_furniture_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.collection_requests
    ADD CONSTRAINT collection_requests_furniture_id_fkey FOREIGN KEY (furniture_id) REFERENCES public.furniture(furniture_id);


--
-- Name: collection_requests collection_requests_partner_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.collection_requests
    ADD CONSTRAINT collection_requests_partner_id_fkey FOREIGN KEY (partner_id) REFERENCES public.partners(partner_id);


--
-- Name: collection_requests collection_requests_rejected_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.collection_requests
    ADD CONSTRAINT collection_requests_rejected_by_fkey FOREIGN KEY (rejected_by) REFERENCES public.users(user_id);


--
-- Name: collection_requests collection_requests_verified_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.collection_requests
    ADD CONSTRAINT collection_requests_verified_by_fkey FOREIGN KEY (verified_by) REFERENCES public.users(user_id);


--
-- Name: furniture furniture_category_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.furniture
    ADD CONSTRAINT furniture_category_id_fkey FOREIGN KEY (category_id) REFERENCES public.categories(category_id);


--
-- Name: furniture_images furniture_images_furniture_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.furniture_images
    ADD CONSTRAINT furniture_images_furniture_id_fkey FOREIGN KEY (furniture_id) REFERENCES public.furniture(furniture_id);


--
-- Name: furniture furniture_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.furniture
    ADD CONSTRAINT furniture_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.users(user_id);


--
-- Name: notifications notifications_assessment_review_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.notifications
    ADD CONSTRAINT notifications_assessment_review_id_fkey FOREIGN KEY (assessment_review_id) REFERENCES public.assessment_reviews(review_id) ON DELETE SET NULL;


--
-- Name: notifications notifications_collection_request_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.notifications
    ADD CONSTRAINT notifications_collection_request_id_fkey FOREIGN KEY (collection_request_id) REFERENCES public.collection_requests(request_id) ON DELETE SET NULL;


--
-- Name: notifications notifications_support_request_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.notifications
    ADD CONSTRAINT notifications_support_request_id_fkey FOREIGN KEY (support_request_id) REFERENCES public.support_requests(support_id) ON DELETE SET NULL;


--
-- Name: notifications notifications_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.notifications
    ADD CONSTRAINT notifications_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.users(user_id);


--
-- Name: partner_application_history partner_application_history_admin_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.partner_application_history
    ADD CONSTRAINT partner_application_history_admin_id_fkey FOREIGN KEY (admin_id) REFERENCES public.users(user_id);


--
-- Name: partner_application_history partner_application_history_partner_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.partner_application_history
    ADD CONSTRAINT partner_application_history_partner_id_fkey FOREIGN KEY (partner_id) REFERENCES public.partners(partner_id);


--
-- Name: partner_categories partner_categories_category_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.partner_categories
    ADD CONSTRAINT partner_categories_category_id_fkey FOREIGN KEY (category_id) REFERENCES public.categories(category_id);


--
-- Name: partner_categories partner_categories_partner_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.partner_categories
    ADD CONSTRAINT partner_categories_partner_id_fkey FOREIGN KEY (partner_id) REFERENCES public.partners(partner_id);


--
-- Name: partner_change_requests partner_change_requests_partner_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.partner_change_requests
    ADD CONSTRAINT partner_change_requests_partner_id_fkey FOREIGN KEY (partner_id) REFERENCES public.partners(partner_id);


--
-- Name: partner_change_requests partner_change_requests_reviewed_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.partner_change_requests
    ADD CONSTRAINT partner_change_requests_reviewed_by_fkey FOREIGN KEY (reviewed_by) REFERENCES public.users(user_id);


--
-- Name: partner_matches partner_matches_partner_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.partner_matches
    ADD CONSTRAINT partner_matches_partner_id_fkey FOREIGN KEY (partner_id) REFERENCES public.partners(partner_id);


--
-- Name: partner_matches partner_matches_request_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.partner_matches
    ADD CONSTRAINT partner_matches_request_id_fkey FOREIGN KEY (request_id) REFERENCES public.collection_requests(request_id);


--
-- Name: partners partners_reviewed_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.partners
    ADD CONSTRAINT partners_reviewed_by_fkey FOREIGN KEY (reviewed_by) REFERENCES public.users(user_id);


--
-- Name: partners partners_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.partners
    ADD CONSTRAINT partners_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.users(user_id);


--
-- Name: reward_redemptions reward_redemptions_reward_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.reward_redemptions
    ADD CONSTRAINT reward_redemptions_reward_id_fkey FOREIGN KEY (reward_id) REFERENCES public.rewards(reward_id);


--
-- Name: reward_redemptions reward_redemptions_transaction_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.reward_redemptions
    ADD CONSTRAINT reward_redemptions_transaction_id_fkey FOREIGN KEY (transaction_id) REFERENCES public.reward_transactions(transaction_id);


--
-- Name: reward_redemptions reward_redemptions_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.reward_redemptions
    ADD CONSTRAINT reward_redemptions_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.users(user_id);


--
-- Name: reward_transactions reward_transactions_request_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.reward_transactions
    ADD CONSTRAINT reward_transactions_request_id_fkey FOREIGN KEY (request_id) REFERENCES public.collection_requests(request_id);


--
-- Name: reward_transactions reward_transactions_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.reward_transactions
    ADD CONSTRAINT reward_transactions_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.users(user_id);


--
-- Name: support_requests support_requests_responded_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.support_requests
    ADD CONSTRAINT support_requests_responded_by_fkey FOREIGN KEY (responded_by) REFERENCES public.users(user_id);


--
-- Name: support_requests support_requests_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.support_requests
    ADD CONSTRAINT support_requests_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.users(user_id);


--
-- Name: user_addresses user_addresses_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.user_addresses
    ADD CONSTRAINT user_addresses_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.users(user_id);


--
-- PostgreSQL database dump complete
--

\unrestrict ckLRx9xgDadjfbuAjaMnkgCvrwv9dAz8xUsnYhMxgqPPtrjbu3ulkB3g6J7zuXI

