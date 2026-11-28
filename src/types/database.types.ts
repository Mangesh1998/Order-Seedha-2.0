export type Json =
  | string
  | number
  | boolean
  | null
  | { [key: string]: Json | undefined }
  | Json[]

export type UserRole = "customer" | "merchant" | "admin";
export type OrderStatus = "pending" | "accepted" | "preparing" | "ready" | "completed" | "cancelled";
export type ProductType = "packaged" | "loose";
export type PaymentMethod = "upi" | "card" | "cod";
export type InventoryMovementType =
  | "order_reservation"
  | "order_release"
  | "order_fulfillment"
  | "counter_sale"
  | "stock_inward"
  | "manual_correction"
  | "damage_spoilage";

export interface Database {
  public: {
    Tables: {
      profiles: {
        Row: {
          id: string;
          email: string;
          full_name: string;
          phone: string | null;
          role: UserRole;
          created_at: string;
        };
        Insert: {
          id: string;
          email: string;
          full_name: string;
          phone?: string | null;
          role?: UserRole;
          created_at?: string;
        };
        Update: {
          email?: string;
          full_name?: string;
          phone?: string | null;
          role?: UserRole;
        };
      };
      shops: {
        Row: {
          id: string;
          name: string;
          owner_name: string;
          address: string;
          phone: string;
          is_active: boolean;
          is_accepting_orders: boolean;
          created_at: string;
        };
        Insert: {
          id?: string;
          name: string;
          owner_name: string;
          address: string;
          phone: string;
          is_active?: boolean;
          is_accepting_orders?: boolean;
          created_at?: string;
        };
        Update: {
          name?: string;
          owner_name?: string;
          address?: string;
          phone?: string;
          is_active?: boolean;
          is_accepting_orders?: boolean;
        };
      };
      shop_members: {
        Row: {
          id: string;
          shop_id: string;
          user_id: string;
          role: string;
        };
        Insert: {
          id?: string;
          shop_id: string;
          user_id: string;
          role?: string;
        };
        Update: {
          role?: string;
        };
      };
      products: {
        Row: {
          id: string;
          name: string;
          category: string;
          product_type: ProductType;
          base_unit: string;
          description: string | null;
          image_url: string | null;
        };
        Insert: {
          id?: string;
          name: string;
          category: string;
          product_type: ProductType;
          base_unit: string;
          description?: string | null;
          image_url?: string | null;
        };
        Update: {
          name?: string;
          category?: string;
          product_type?: ProductType;
          base_unit?: string;
          description?: string | null;
          image_url?: string | null;
        };
      };
      shop_inventory: {
        Row: {
          id: string;
          shop_id: string;
          product_id: string;
          price: number;
          stock_quantity: number;
          reserved_quantity: number;
          base_unit: string;
          low_stock_threshold: number;
          is_available: boolean;
          updated_at: string;
        };
        Insert: {
          id?: string;
          shop_id: string;
          product_id: string;
          price: number;
          stock_quantity?: number;
          reserved_quantity?: number;
          base_unit: string;
          low_stock_threshold?: number;
          is_available?: boolean;
          updated_at?: string;
        };
        Update: {
          price?: number;
          stock_quantity?: number;
          reserved_quantity?: number;
          base_unit?: string;
          low_stock_threshold?: number;
          is_available?: boolean;
          updated_at?: string;
        };
      };
      orders: {
        Row: {
          id: string;
          shop_id: string;
          customer_id: string;
          status: OrderStatus;
          subtotal: number;
          delivery_fee: number;
          total_amount: number;
          payment_method: PaymentMethod;
          simulated_payment_status: string;
          collection_status: string;
          cancellation_reason: string | null;
          auto_cancel_at: string;
          created_at: string;
          updated_at: string;
        };
        Insert: {
          id?: string;
          shop_id: string;
          customer_id: string;
          status?: OrderStatus;
          subtotal: number;
          delivery_fee?: number;
          total_amount: number;
          payment_method: PaymentMethod;
          simulated_payment_status?: string;
          collection_status?: string;
          cancellation_reason?: string | null;
          auto_cancel_at?: string;
          created_at?: string;
          updated_at?: string;
        };
        Update: {
          status?: OrderStatus;
          subtotal?: number;
          delivery_fee?: number;
          total_amount?: number;
          payment_method?: PaymentMethod;
          simulated_payment_status?: string;
          collection_status?: string;
          cancellation_reason?: string | null;
          auto_cancel_at?: string;
          updated_at?: string;
        };
      };
      order_items: {
        Row: {
          id: string;
          order_id: string;
          shop_inventory_id: string;
          product_name_snapshot: string;
          unit_chosen: string;
          quantity: number;
          normalized_base_quantity: number;
          unit_price: number;
          total_price: number;
        };
        Insert: {
          id?: string;
          order_id: string;
          shop_inventory_id: string;
          product_name_snapshot: string;
          unit_chosen: string;
          quantity: number;
          normalized_base_quantity: number;
          unit_price: number;
          total_price: number;
        };
        Update: {
          product_name_snapshot?: string;
          unit_chosen?: string;
          quantity?: number;
          normalized_base_quantity?: number;
          unit_price?: number;
          total_price?: number;
        };
      };
      order_status_events: {
        Row: {
          id: string;
          order_id: string;
          from_status: string;
          to_status: string;
          changed_by: string | null;
          notes_or_reason: string | null;
          created_at: string;
        };
        Insert: {
          id?: string;
          order_id: string;
          from_status: string;
          to_status: string;
          changed_by?: string | null;
          notes_or_reason?: string | null;
          created_at?: string;
        };
        Update: never;
      };
      inventory_movements: {
        Row: {
          id: string;
          shop_inventory_id: string;
          order_id: string | null;
          billing_reference: string | null;
          actor_id: string | null;
          actor_type: "user" | "system";
          movement_type: InventoryMovementType;
          quantity_change: number;
          reserved_change: number;
          physical_stock_before: number;
          physical_stock_after: number;
          reserved_stock_before: number;
          reserved_stock_after: number;
          reason: string;
          created_at: string;
        };
        Insert: {
          id?: string;
          shop_inventory_id: string;
          order_id?: string | null;
          billing_reference?: string | null;
          actor_id?: string | null;
          actor_type?: "user" | "system";
          movement_type: InventoryMovementType;
          quantity_change: number;
          reserved_change: number;
          physical_stock_before: number;
          physical_stock_after: number;
          reserved_stock_before: number;
          reserved_stock_after: number;
          reason: string;
          created_at?: string;
        };
        Update: never;
      };
    };
  };
}
