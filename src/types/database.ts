export type Json =
  | string
  | number
  | boolean
  | null
  | { [key: string]: Json | undefined }
  | Json[];

export type UserRole = 'admin' | 'user';
export type QuotationStatus = 'draft' | 'generated' | 'sent' | 'accepted' | 'rejected';
export type PricingType = 'fixed' | 'variable';
export type AttachmentType =
  | 'proposal_pdf'
  | 'signed_contract'
  | 'floor_plan'
  | 'design_render'
  | 'document';
export type NotificationType =
  | 'info'
  | 'quotation_sent'
  | 'quotation_accepted'
  | 'quotation_rejected'
  | 'system';

export interface Database {
  public: {
    Tables: {
      profiles: {
        Row: {
          id: string;
          email: string | null;
          full_name: string;
          phone: string | null;
          avatar_url: string | null;
          role: UserRole;
          is_active: boolean;
          created_at: string;
          updated_at: string;
        };
        Insert: {
          id: string;
          email?: string | null;
          full_name?: string;
          phone?: string | null;
          avatar_url?: string | null;
          role?: UserRole;
          is_active?: boolean;
          created_at?: string;
          updated_at?: string;
        };
        Update: {
          id?: string;
          email?: string | null;
          full_name?: string;
          phone?: string | null;
          avatar_url?: string | null;
          role?: UserRole;
          is_active?: boolean;
          created_at?: string;
          updated_at?: string;
        };
        Relationships: [];
      };
      pricing_config: {
        Row: {
          id: string;
          config_key: string;
          global_base_rate: number;
          default_selling_rate: number;
          currency: string;
          updated_by: string | null;
          created_at: string;
          updated_at: string;
        };
        Insert: {
          id?: string;
          config_key?: string;
          global_base_rate?: number;
          default_selling_rate?: number;
          currency?: string;
          updated_by?: string | null;
          created_at?: string;
          updated_at?: string;
        };
        Update: {
          id?: string;
          config_key?: string;
          global_base_rate?: number;
          default_selling_rate?: number;
          currency?: string;
          updated_by?: string | null;
          created_at?: string;
          updated_at?: string;
        };
        Relationships: [
          {
            foreignKeyName: 'pricing_config_updated_by_fkey';
            columns: ['updated_by'];
            referencedRelation: 'profiles';
            referencedColumns: ['id'];
          },
        ];
      };
      catalog_rooms: {
        Row: {
          id: string;
          code: string | null;
          name: string;
          is_custom: boolean;
          is_active: boolean;
          sort_order: number;
          created_at: string;
          updated_at: string;
        };
        Insert: {
          id?: string;
          code?: string | null;
          name: string;
          is_custom?: boolean;
          is_active?: boolean;
          sort_order?: number;
          created_at?: string;
          updated_at?: string;
        };
        Update: {
          id?: string;
          code?: string | null;
          name?: string;
          is_custom?: boolean;
          is_active?: boolean;
          sort_order?: number;
          created_at?: string;
          updated_at?: string;
        };
        Relationships: [];
      };
      catalog_categories: {
        Row: {
          id: string;
          room_id: string;
          code: string | null;
          name: string;
          is_active: boolean;
          sort_order: number;
          created_at: string;
          updated_at: string;
        };
        Insert: {
          id?: string;
          room_id: string;
          code?: string | null;
          name: string;
          is_active?: boolean;
          sort_order?: number;
          created_at?: string;
          updated_at?: string;
        };
        Update: {
          id?: string;
          room_id?: string;
          code?: string | null;
          name?: string;
          is_active?: boolean;
          sort_order?: number;
          created_at?: string;
          updated_at?: string;
        };
        Relationships: [
          {
            foreignKeyName: 'catalog_categories_room_id_fkey';
            columns: ['room_id'];
            referencedRelation: 'catalog_rooms';
            referencedColumns: ['id'];
          },
        ];
      };
      catalog_sub_categories: {
        Row: {
          id: string;
          category_id: string;
          code: string | null;
          name: string;
          pricing_type: PricingType;
          rate: number;
          base_rate: number | null;
          description: string | null;
          is_active: boolean;
          sort_order: number;
          created_at: string;
          updated_at: string;
        };
        Insert: {
          id?: string;
          category_id: string;
          code?: string | null;
          name: string;
          pricing_type?: PricingType;
          rate?: number;
          base_rate?: number | null;
          description?: string | null;
          is_active?: boolean;
          sort_order?: number;
          created_at?: string;
          updated_at?: string;
        };
        Update: {
          id?: string;
          category_id?: string;
          code?: string | null;
          name?: string;
          pricing_type?: PricingType;
          rate?: number;
          base_rate?: number | null;
          description?: string | null;
          is_active?: boolean;
          sort_order?: number;
          created_at?: string;
          updated_at?: string;
        };
        Relationships: [
          {
            foreignKeyName: 'catalog_sub_categories_category_id_fkey';
            columns: ['category_id'];
            referencedRelation: 'catalog_categories';
            referencedColumns: ['id'];
          },
        ];
      };
      company_settings: {
        Row: {
          id: string;
          settings_key: string;
          company_name: string;
          tagline: string;
          phone: string;
          email: string;
          website: string;
          address_line1: string;
          address_line2: string;
          city: string;
          state: string;
          pincode: string;
          gstin: string;
          pan: string;
          logo_url: string | null;
          default_validity_days: number;
          default_gst_percent: number;
          enable_gst_by_default: boolean;
          max_user_discount_percent: number;
          updated_by: string | null;
          created_at: string;
          updated_at: string;
        };
        Insert: {
          id?: string;
          settings_key?: string;
          company_name?: string;
          tagline?: string;
          phone?: string;
          email?: string;
          website?: string;
          address_line1?: string;
          address_line2?: string;
          city?: string;
          state?: string;
          pincode?: string;
          gstin?: string;
          pan?: string;
          logo_url?: string | null;
          default_validity_days?: number;
          default_gst_percent?: number;
          enable_gst_by_default?: boolean;
          max_user_discount_percent?: number;
          updated_by?: string | null;
          created_at?: string;
          updated_at?: string;
        };
        Update: {
          id?: string;
          settings_key?: string;
          company_name?: string;
          tagline?: string;
          phone?: string;
          email?: string;
          website?: string;
          address_line1?: string;
          address_line2?: string;
          city?: string;
          state?: string;
          pincode?: string;
          gstin?: string;
          pan?: string;
          logo_url?: string | null;
          default_validity_days?: number;
          default_gst_percent?: number;
          enable_gst_by_default?: boolean;
          max_user_discount_percent?: number;
          updated_by?: string | null;
          created_at?: string;
          updated_at?: string;
        };
        Relationships: [
          {
            foreignKeyName: 'company_settings_updated_by_fkey';
            columns: ['updated_by'];
            referencedRelation: 'profiles';
            referencedColumns: ['id'];
          },
        ];
      };
      payment_milestones: {
        Row: {
          id: string;
          company_settings_id: string;
          percentage: number;
          stage: string;
          sort_order: number;
          created_at: string;
          updated_at: string;
        };
        Insert: {
          id?: string;
          company_settings_id: string;
          percentage: number;
          stage: string;
          sort_order?: number;
          created_at?: string;
          updated_at?: string;
        };
        Update: {
          id?: string;
          company_settings_id?: string;
          percentage?: number;
          stage?: string;
          sort_order?: number;
          created_at?: string;
          updated_at?: string;
        };
        Relationships: [
          {
            foreignKeyName: 'payment_milestones_company_settings_id_fkey';
            columns: ['company_settings_id'];
            referencedRelation: 'company_settings';
            referencedColumns: ['id'];
          },
        ];
      };
      material_specifications: {
        Row: {
          id: string;
          company_settings_id: string;
          description: string;
          spec: string;
          brand: string;
          sort_order: number;
          created_at: string;
          updated_at: string;
        };
        Insert: {
          id?: string;
          company_settings_id: string;
          description: string;
          spec?: string;
          brand?: string;
          sort_order?: number;
          created_at?: string;
          updated_at?: string;
        };
        Update: {
          id?: string;
          company_settings_id?: string;
          description?: string;
          spec?: string;
          brand?: string;
          sort_order?: number;
          created_at?: string;
          updated_at?: string;
        };
        Relationships: [
          {
            foreignKeyName: 'material_specifications_company_settings_id_fkey';
            columns: ['company_settings_id'];
            referencedRelation: 'company_settings';
            referencedColumns: ['id'];
          },
        ];
      };
      terms_and_conditions: {
        Row: {
          id: string;
          company_settings_id: string;
          clause_text: string;
          is_active: boolean;
          sort_order: number;
          created_at: string;
          updated_at: string;
        };
        Insert: {
          id?: string;
          company_settings_id: string;
          clause_text: string;
          is_active?: boolean;
          sort_order?: number;
          created_at?: string;
          updated_at?: string;
        };
        Update: {
          id?: string;
          company_settings_id?: string;
          clause_text?: string;
          is_active?: boolean;
          sort_order?: number;
          created_at?: string;
          updated_at?: string;
        };
        Relationships: [
          {
            foreignKeyName: 'terms_and_conditions_company_settings_id_fkey';
            columns: ['company_settings_id'];
            referencedRelation: 'company_settings';
            referencedColumns: ['id'];
          },
        ];
      };
      custom_document_sections: {
        Row: {
          id: string;
          company_settings_id: string;
          title: string;
          sort_order: number;
          created_at: string;
          updated_at: string;
        };
        Insert: {
          id?: string;
          company_settings_id: string;
          title?: string;
          sort_order?: number;
          created_at?: string;
          updated_at?: string;
        };
        Update: {
          id?: string;
          company_settings_id?: string;
          title?: string;
          sort_order?: number;
          created_at?: string;
          updated_at?: string;
        };
        Relationships: [
          {
            foreignKeyName: 'custom_document_sections_company_settings_id_fkey';
            columns: ['company_settings_id'];
            referencedRelation: 'company_settings';
            referencedColumns: ['id'];
          },
        ];
      };
      custom_section_points: {
        Row: {
          id: string;
          section_id: string;
          point_text: string;
          sort_order: number;
          created_at: string;
          updated_at: string;
        };
        Insert: {
          id?: string;
          section_id: string;
          point_text: string;
          sort_order?: number;
          created_at?: string;
          updated_at?: string;
        };
        Update: {
          id?: string;
          section_id?: string;
          point_text?: string;
          sort_order?: number;
          created_at?: string;
          updated_at?: string;
        };
        Relationships: [
          {
            foreignKeyName: 'custom_section_points_section_id_fkey';
            columns: ['section_id'];
            referencedRelation: 'custom_document_sections';
            referencedColumns: ['id'];
          },
        ];
      };
      customers: {
        Row: {
          id: string;
          customer_name: string;
          contact_number: string;
          email: string | null;
          default_project_location: string | null;
          notes: string | null;
          created_by: string | null;
          created_by_name: string;
          created_at: string;
          updated_at: string;
        };
        Insert: {
          id?: string;
          customer_name: string;
          contact_number: string;
          email?: string | null;
          default_project_location?: string | null;
          notes?: string | null;
          created_by?: string | null;
          created_by_name?: string;
          created_at?: string;
          updated_at?: string;
        };
        Update: {
          id?: string;
          customer_name?: string;
          contact_number?: string;
          email?: string | null;
          default_project_location?: string | null;
          notes?: string | null;
          created_by?: string | null;
          created_by_name?: string;
          created_at?: string;
          updated_at?: string;
        };
        Relationships: [
          {
            foreignKeyName: 'customers_created_by_fkey';
            columns: ['created_by'];
            referencedRelation: 'profiles';
            referencedColumns: ['id'];
          },
        ];
      };
      quotations: {
        Row: {
          id: string;
          legacy_id: string | null;
          reference_number: string;
          customer_id: string | null;
          created_by: string | null;
          created_by_name: string;
          customer_name: string;
          contact_number: string;
          customer_email: string | null;
          project_name: string;
          project_location: string;
          quotation_date: string;
          status: QuotationStatus;
          validity_days: number;
          notes: string | null;
          terms_and_conditions: string[] | null;
          total_rooms: number;
          total_items: number;
          total_base_price: number;
          total_final_price: number;
          discount_percent: number;
          discount_amount: number;
          tax_percent: number;
          tax_amount: number;
          grand_total: number;
          client_responded_at: string | null;
          client_response_note: string | null;
          created_at: string;
          updated_at: string;
        };
        Insert: {
          id?: string;
          legacy_id?: string | null;
          reference_number: string;
          customer_id?: string | null;
          created_by?: string | null;
          created_by_name?: string;
          customer_name: string;
          contact_number: string;
          customer_email?: string | null;
          project_name: string;
          project_location: string;
          quotation_date?: string;
          status?: QuotationStatus;
          validity_days?: number;
          notes?: string | null;
          terms_and_conditions?: string[] | null;
          total_rooms?: number;
          total_items?: number;
          total_base_price?: number;
          total_final_price?: number;
          discount_percent?: number;
          discount_amount?: number;
          tax_percent?: number;
          tax_amount?: number;
          grand_total?: number;
          client_responded_at?: string | null;
          client_response_note?: string | null;
          created_at?: string;
          updated_at?: string;
        };
        Update: {
          id?: string;
          legacy_id?: string | null;
          reference_number?: string;
          customer_id?: string | null;
          created_by?: string | null;
          created_by_name?: string;
          customer_name?: string;
          contact_number?: string;
          customer_email?: string | null;
          project_name?: string;
          project_location?: string;
          quotation_date?: string;
          status?: QuotationStatus;
          validity_days?: number;
          notes?: string | null;
          terms_and_conditions?: string[] | null;
          total_rooms?: number;
          total_items?: number;
          total_base_price?: number;
          total_final_price?: number;
          discount_percent?: number;
          discount_amount?: number;
          tax_percent?: number;
          tax_amount?: number;
          grand_total?: number;
          client_responded_at?: string | null;
          client_response_note?: string | null;
          created_at?: string;
          updated_at?: string;
        };
        Relationships: [
          {
            foreignKeyName: 'quotations_customer_id_fkey';
            columns: ['customer_id'];
            referencedRelation: 'customers';
            referencedColumns: ['id'];
          },
          {
            foreignKeyName: 'quotations_created_by_fkey';
            columns: ['created_by'];
            referencedRelation: 'profiles';
            referencedColumns: ['id'];
          },
        ];
      };
      quotation_rooms: {
        Row: {
          id: string;
          quotation_id: string;
          catalog_room_id: string | null;
          room_code: string | null;
          room_name: string;
          room_area: number | null;
          sort_order: number;
          created_at: string;
          updated_at: string;
        };
        Insert: {
          id?: string;
          quotation_id: string;
          catalog_room_id?: string | null;
          room_code?: string | null;
          room_name: string;
          room_area?: number | null;
          sort_order?: number;
          created_at?: string;
          updated_at?: string;
        };
        Update: {
          id?: string;
          quotation_id?: string;
          catalog_room_id?: string | null;
          room_code?: string | null;
          room_name?: string;
          room_area?: number | null;
          sort_order?: number;
          created_at?: string;
          updated_at?: string;
        };
        Relationships: [
          {
            foreignKeyName: 'quotation_rooms_quotation_id_fkey';
            columns: ['quotation_id'];
            referencedRelation: 'quotations';
            referencedColumns: ['id'];
          },
          {
            foreignKeyName: 'quotation_rooms_catalog_room_id_fkey';
            columns: ['catalog_room_id'];
            referencedRelation: 'catalog_rooms';
            referencedColumns: ['id'];
          },
        ];
      };
      quotation_line_items: {
        Row: {
          id: string;
          quotation_room_id: string;
          quotation_id: string;
          catalog_category_id: string | null;
          catalog_sub_category_id: string | null;
          category_code: string | null;
          category_name: string;
          sub_category_code: string | null;
          sub_category_name: string;
          pricing_type: PricingType;
          rate_per_sqft: number;
          selling_rate_per_sqft: number;
          height: number | null;
          width: number | null;
          area: number;
          base_price: number;
          final_price: number;
          notes: string | null;
          description: string | null;
          sort_order: number;
          created_at: string;
          updated_at: string;
        };
        Insert: {
          id?: string;
          quotation_room_id: string;
          quotation_id: string;
          catalog_category_id?: string | null;
          catalog_sub_category_id?: string | null;
          category_code?: string | null;
          category_name: string;
          sub_category_code?: string | null;
          sub_category_name: string;
          pricing_type?: PricingType;
          rate_per_sqft?: number;
          selling_rate_per_sqft?: number;
          height?: number | null;
          width?: number | null;
          area?: number;
          base_price?: number;
          final_price?: number;
          notes?: string | null;
          description?: string | null;
          sort_order?: number;
          created_at?: string;
          updated_at?: string;
        };
        Update: {
          id?: string;
          quotation_room_id?: string;
          quotation_id?: string;
          catalog_category_id?: string | null;
          catalog_sub_category_id?: string | null;
          category_code?: string | null;
          category_name?: string;
          sub_category_code?: string | null;
          sub_category_name?: string;
          pricing_type?: PricingType;
          rate_per_sqft?: number;
          selling_rate_per_sqft?: number;
          height?: number | null;
          width?: number | null;
          area?: number;
          base_price?: number;
          final_price?: number;
          notes?: string | null;
          description?: string | null;
          sort_order?: number;
          created_at?: string;
          updated_at?: string;
        };
        Relationships: [
          {
            foreignKeyName: 'quotation_line_items_quotation_room_id_fkey';
            columns: ['quotation_room_id'];
            referencedRelation: 'quotation_rooms';
            referencedColumns: ['id'];
          },
          {
            foreignKeyName: 'quotation_line_items_quotation_id_fkey';
            columns: ['quotation_id'];
            referencedRelation: 'quotations';
            referencedColumns: ['id'];
          },
          {
            foreignKeyName: 'quotation_line_items_catalog_category_id_fkey';
            columns: ['catalog_category_id'];
            referencedRelation: 'catalog_categories';
            referencedColumns: ['id'];
          },
          {
            foreignKeyName: 'quotation_line_items_catalog_sub_category_id_fkey';
            columns: ['catalog_sub_category_id'];
            referencedRelation: 'catalog_sub_categories';
            referencedColumns: ['id'];
          },
        ];
      };
      quotation_attachments: {
        Row: {
          id: string;
          quotation_id: string;
          uploaded_by: string | null;
          bucket_id: string;
          file_path: string;
          file_name: string;
          mime_type: string | null;
          file_size_bytes: number | null;
          attachment_type: AttachmentType;
          visible_to_user: boolean;
          created_at: string;
          updated_at: string;
        };
        Insert: {
          id?: string;
          quotation_id: string;
          uploaded_by?: string | null;
          bucket_id?: string;
          file_path: string;
          file_name: string;
          mime_type?: string | null;
          file_size_bytes?: number | null;
          attachment_type?: AttachmentType;
          visible_to_user?: boolean;
          created_at?: string;
          updated_at?: string;
        };
        Update: {
          id?: string;
          quotation_id?: string;
          uploaded_by?: string | null;
          bucket_id?: string;
          file_path?: string;
          file_name?: string;
          mime_type?: string | null;
          file_size_bytes?: number | null;
          attachment_type?: AttachmentType;
          visible_to_user?: boolean;
          created_at?: string;
          updated_at?: string;
        };
        Relationships: [
          {
            foreignKeyName: 'quotation_attachments_quotation_id_fkey';
            columns: ['quotation_id'];
            referencedRelation: 'quotations';
            referencedColumns: ['id'];
          },
          {
            foreignKeyName: 'quotation_attachments_uploaded_by_fkey';
            columns: ['uploaded_by'];
            referencedRelation: 'profiles';
            referencedColumns: ['id'];
          },
        ];
      };
      notifications: {
        Row: {
          id: string;
          user_id: string;
          quotation_id: string | null;
          title: string;
          message: string;
          type: NotificationType;
          is_read: boolean;
          read_at: string | null;
          created_at: string;
          updated_at: string;
        };
        Insert: {
          id?: string;
          user_id: string;
          quotation_id?: string | null;
          title: string;
          message: string;
          type?: NotificationType;
          is_read?: boolean;
          read_at?: string | null;
          created_at?: string;
          updated_at?: string;
        };
        Update: {
          id?: string;
          user_id?: string;
          quotation_id?: string | null;
          title?: string;
          message?: string;
          type?: NotificationType;
          is_read?: boolean;
          read_at?: string | null;
          created_at?: string;
          updated_at?: string;
        };
        Relationships: [
          {
            foreignKeyName: 'notifications_user_id_fkey';
            columns: ['user_id'];
            referencedRelation: 'profiles';
            referencedColumns: ['id'];
          },
          {
            foreignKeyName: 'notifications_quotation_id_fkey';
            columns: ['quotation_id'];
            referencedRelation: 'quotations';
            referencedColumns: ['id'];
          },
        ];
      };
      activity_logs: {
        Row: {
          id: string;
          actor_id: string | null;
          actor_role: UserRole | null;
          entity_type: string;
          entity_id: string | null;
          action: string;
          metadata: Json;
          created_at: string;
        };
        Insert: {
          id?: string;
          actor_id?: string | null;
          actor_role?: UserRole | null;
          entity_type: string;
          entity_id?: string | null;
          action: string;
          metadata?: Json;
          created_at?: string;
        };
        Update: {
          id?: string;
          actor_id?: string | null;
          actor_role?: UserRole | null;
          entity_type?: string;
          entity_id?: string | null;
          action?: string;
          metadata?: Json;
          created_at?: string;
        };
        Relationships: [
          {
            foreignKeyName: 'activity_logs_actor_id_fkey';
            columns: ['actor_id'];
            referencedRelation: 'profiles';
            referencedColumns: ['id'];
          },
        ];
      };
    };
    Views: {
      dashboard_stats: {
        Row: {
          total_quotations: number;
          draft_count: number;
          generated_count: number;
          sent_count: number;
          accepted_count: number;
          accepted_value: number;
          rejected_count: number;
          rejected_value: number;
          total_pipeline_value: number;
        };
        Relationships: [];
      };
      admin_user_quotation_stats: {
        Row: {
          user_id: string;
          full_name: string;
          email: string | null;
          role: UserRole;
          is_active: boolean;
          total_quotations: number;
          draft_count: number;
          generated_count: number;
          sent_count: number;
          accepted_count: number;
          rejected_count: number;
          total_quoted_value: number;
          accepted_value: number;
          total_base_cost: number;
          total_margin: number;
          last_quotation_at: string | null;
        };
        Relationships: [];
      };
      user_catalog_view: {
        Row: {
          room_id: string;
          room_name: string;
          is_custom: boolean;
          room_sort_order: number;
          category_id: string;
          category_name: string;
          category_sort_order: number;
          sub_category_id: string;
          sub_category_name: string;
          pricing_type: PricingType;
          selling_rate: number;
          description: string | null;
          sub_sort_order: number;
        };
        Relationships: [];
      };
      user_quotations_view: {
        Row: {
          id: string;
          reference_number: string;
          customer_id: string | null;
          created_by: string | null;
          created_by_name: string;
          customer_name: string;
          contact_number: string;
          customer_email: string | null;
          project_name: string;
          project_location: string;
          quotation_date: string;
          status: QuotationStatus;
          validity_days: number;
          notes: string | null;
          terms_and_conditions: string[] | null;
          total_rooms: number;
          total_items: number;
          total_final_price: number;
          discount_percent: number;
          discount_amount: number;
          tax_percent: number;
          tax_amount: number;
          grand_total: number;
          created_at: string;
          updated_at: string;
        };
        Relationships: [];
      };
      user_quotation_rooms_view: {
        Row: {
          id: string;
          quotation_id: string;
          catalog_room_id: string | null;
          room_name: string;
          room_area: number | null;
          sort_order: number;
          created_at: string;
          updated_at: string;
        };
        Relationships: [];
      };
      user_quotation_line_items_view: {
        Row: {
          id: string;
          quotation_room_id: string;
          quotation_id: string;
          catalog_category_id: string | null;
          catalog_sub_category_id: string | null;
          category_name: string;
          sub_category_name: string;
          pricing_type: PricingType;
          selling_rate_per_sqft: number;
          height: number | null;
          width: number | null;
          area: number;
          final_price: number;
          notes: string | null;
          description: string | null;
          sort_order: number;
          created_at: string;
          updated_at: string;
        };
        Relationships: [];
      };
    };
    Functions: {
      is_admin: {
        Args: Record<PropertyKey, never>;
        Returns: boolean;
      };
      is_active_user: {
        Args: Record<PropertyKey, never>;
        Returns: boolean;
      };
      is_quotation_creator: {
        Args: { p_quotation_id: string };
        Returns: boolean;
      };
      recalculate_quotation_totals: {
        Args: { p_quotation_id: string };
        Returns: undefined;
      };
      save_user_quotation: {
        Args: { p_payload: Json };
        Returns: Database['public']['Views']['user_quotations_view']['Row'];
      };
      update_user_quotation_status: {
        Args: {
          p_quotation_id: string;
          p_status: QuotationStatus;
        };
        Returns: Database['public']['Views']['user_quotations_view']['Row'];
      };
    };
    Enums: {
      user_role: UserRole;
      quotation_status: QuotationStatus;
      pricing_type: PricingType;
      attachment_type: AttachmentType;
      notification_type: NotificationType;
    };
    CompositeTypes: {
      [_ in never]: never;
    };
  };
}
