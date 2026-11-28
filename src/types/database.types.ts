export type Json =
  | string
  | number
  | boolean
  | null
  | { [key: string]: Json | undefined }
  | Json[];

export type UserRole = "customer" | "merchant" | "admin";
export type OrderStatus = "pending" | "accepted" | "preparing" | "ready" | "completed" | "cancelled" | "rejected";
export type DeliveryType = "pickup" | "delivery";
export type PaymentMethod = "cash" | "upi" | "card";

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
          updated_at: string;
        };
        Insert: {
          id: string;
          email: string;
          full_name: string;
          phone?: string | null;
          role?: UserRole;
          created_at?: string;
          updated_at?: string;
        };
        Update: {
          id?: string;
          email?: string;
          full_name?: string;
          phone?: string | null;
          role?: UserRole;
          updated_at?: string;
        };
      };
      shops: {
        Row: {
          id: string;
          name: string;
          owner_name: string;
          address: string;
          city: string;
          phone: string;
          is_active: boolean;
          is_accepting_orders: boolean;
          created_at: string;
          updated_at: string;
        };
        Insert: {
          id?: string;
          name: string;
          owner_name: string;
          address: string;
          city?: string;
          phone: string;
          is_active?: boolean;
          is_accepting_orders?: boolean;
          created_at?: string;
          updated_at?: string;
        };
        Update: {
          name?: string;
          owner_name?: string;
          address?: string;
          city?: string;
          phone?: string;
          is_active?: boolean;
          is_accepting_orders?: boolean;
          updated_at?: string;
        };
      };
      shop_members: {
        Row: {
          id: string;
          shop_id: string;
          user_id: string;
          role: string;
          created_at: string;
        };
        Insert: {
          id?: string;
          shop_id: string;
          user_id: string;
          role?: string;
          created_at?: string;
        };
        Update: {
          shop_id?: string;
          user_id?: string;
          role?: string;
        };
      };
      products: {
        Row: {
          id: string;
          name: string;
          marathi_name: string | null;
          category: string;
          is_loose: boolean;
          base_unit: string;
          description: string | null;
          image_url: string | null;
          is_active: boolean;
          created_at: string;
          updated_at: string;
        };
        Insert: {
          id?: string;
          name: string;
          marathi_name?: string | null;
          category: string;
          is_loose?: boolean;
          base_unit?: string;
          description?: string | null;
          image_url?: string | null;
          is_active?: boolean;
          created_at?: string;
          updated_at?: string;
        };
        Update: {
          name?: string;
          marathi_name?: string | null;
          category?: string;
          is_loose?: boolean;
          base_unit?: string;
          description?: string | null;
          image_url?: string | null;
          is_active?: boolean;
          updated_at?: string;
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
          unit: string;
          is_available: boolean;
          low_stock_threshold: number;
          created_at: string;
          updated_at: string;
        };
        Insert: {
          id?: string;
          shop_id: string;
          product_id: string;
          price: number;
          stock_quantity?: number;
          reserved_quantity?: number;
          unit?: string;
          is_available?: boolean;
          low_stock_threshold?: number;
          created_at?: string;
          updated_at?: string;
        };
        Update: {
          price?: number;
          stock_quantity?: number;
          reserved_quantity?: number;
          unit?: string;
          is_available?: boolean;
          low_stock_threshold?: number;
          updated_at?: string;
        };
      };
      orders: {
        Row: {
          id: string;
          shop_id: string;
          customer_id: string;
          status: OrderStatus;
          total_amount: number;
          delivery_type: string;
          payment_method: string;
          payment_status: string;
          notes: string | null;
          auto_cancel_at: string | null;
          created_at: string;
          updated_at: string;
        };
        Insert: {
          id?: string;
          shop_id: string;
          customer_id: string;
          status?: OrderStatus;
          total_amount: number;
          delivery_type?: string;
          payment_method?: string;
          payment_status?: string;
          notes?: string | null;
          auto_cancel_at?: string | null;
          created_at?: string;
          updated_at?: string;
        };
        Update: {
          status?: OrderStatus;
          total_amount?: number;
          delivery_type?: string;
          payment_method?: string;
          payment_status?: string;
          notes?: string | null;
          auto_cancel_at?: string | null;
          updated_at?: string;
        };
      };
      order_items: {
        Row: {
          id: string;
          order_id: string;
          shop_inventory_id: string;
          product_id: string;
          quantity: number;
          unit_price: number;
          total_price: number;
          unit: string;
          created_at: string;
        };
        Insert: {
          id?: string;
          order_id: string;
          shop_inventory_id: string;
          product_id: string;
          quantity: number;
          unit_price: number;
          total_price: number;
          unit?: string;
          created_at?: string;
        };
        Update: {
          quantity?: number;
          unit_price?: number;
          total_price?: number;
          unit?: string;
        };
      };
      order_status_history: {
        Row: {
          id: string;
          order_id: string;
          from_status: string | null;
          to_status: string;
          changed_by: string | null;
          changed_by_role: string | null;
          notes: string | null;
          created_at: string;
        };
        Insert: {
          id?: string;
          order_id: string;
          from_status?: string | null;
          to_status: string;
          changed_by?: string | null;
          changed_by_role?: string | null;
          notes?: string | null;
          created_at?: string;
        };
        Update: never;
      };
      inventory_movements: {
        Row: {
          id: string;
          shop_inventory_id: string;
          order_id: string | null;
          movement_type: string;
          quantity_delta: number;
          balance_physical_before: number;
          balance_physical_after: number;
          balance_reserved_before: number;
          balance_reserved_after: number;
          notes: string | null;
          created_at: string;
        };
        Insert: {
          id?: string;
          shop_inventory_id: string;
          order_id?: string | null;
          movement_type: string;
          quantity_delta: number;
          balance_physical_before: number;
          balance_physical_after: number;
          balance_reserved_before: number;
          balance_reserved_after: number;
          notes?: string | null;
          created_at?: string;
        };
        Update: never;
      };
    };
    Functions: {
      accept_order_and_reserve: {
        Args: { p_order_id: string };
        Returns: Json;
      };
      complete_order_and_deduct: {
        Args: { p_order_id: string };
        Returns: Json;
      };
      cancel_order_and_release: {
        Args: { p_order_id: string; p_reason?: string };
        Returns: Json;
      };
      execute_counter_bill: {
        Args: { p_shop_id: string; p_items: Json; p_notes?: string };
        Returns: Json;
      };
      auto_cancel_expired_orders: {
        Args: Record<PropertyKey, never>;
        Returns: number;
      };
      reconcile_and_fetch_orders: {
        Args: { p_shop_id: string };
        Returns: Json;
      };
    };
  };
}
