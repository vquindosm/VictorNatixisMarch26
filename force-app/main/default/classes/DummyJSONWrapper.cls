/**
 * Wrapper classes for DummyJSON API responses
 * Used for deserializing API responses into strongly typed objects
 */
public class DummyJSONWrapper {
    
    /**
     * Main response wrapper for DummyJSON products endpoint
     */
    public class DummyJSONResponse {
        @AuraEnabled
        public List<DummyProduct> products { get; set; }
        
        @AuraEnabled
        public Integer total { get; set; }
        
        @AuraEnabled
        public Integer skip { get; set; }
        
        @AuraEnabled
        public Integer limit_z { get; set; }
    }
    
    /**
     * Product wrapper matching DummyJSON product structure
     */
    public class DummyProduct {
        @AuraEnabled
        public Integer id { get; set; }
        
        @AuraEnabled
        public String title { get; set; }
        
        @AuraEnabled
        public String description { get; set; }
        
        @AuraEnabled
        public String category { get; set; }
        
        @AuraEnabled
        public String brand { get; set; }
        
        @AuraEnabled
        public Decimal price { get; set; }
        
        @AuraEnabled
        public Integer stock { get; set; }
        
        @AuraEnabled
        public Decimal rating { get; set; }
        
        @AuraEnabled
        public Decimal discountPercentage { get; set; }
        
        @AuraEnabled
        public String thumbnail { get; set; }
        
        @AuraEnabled
        public String sku { get; set; }
    }
    
    /**
     * Search response wrapper
     */
    public class DummySearchResponse {
        @AuraEnabled
        public List<DummyProduct> products { get; set; }
        
        @AuraEnabled
        public Integer total { get; set; }
        
        @AuraEnabled
        public Integer skip { get; set; }
        
        @AuraEnabled
        public Integer limit_z { get; set; }
    }
}