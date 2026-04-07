/**
 * @description       : 
 * @author            : VQM - Cloud Coachers
 * @group             : 
 * @last modified on  : 03-30-2026
 * @last modified by  : VQM - Cloud Coachers
**/
public with sharing class ProdIntegrationController {
    
        @AuraEnabled(cacheable=false)
    public static Map<String, Object> syncProductsFromAPI(Map<String, Object> filters) {
        Map<String, Object> result = new Map<String, Object>();
        try {
            String endpoint = buildAPIEndpoint(filters);
            
            HttpResponse response = makeAPICall(endpoint, 'GET');
            
            if (response.getStatusCode() == 200) {
                DummyJSONWrapper.DummyJSONResponse apiResponse = 
                    (DummyJSONWrapper.DummyJSONResponse) JSON.deserialize(
                        response.getBody(), 
                        DummyJSONWrapper.DummyJSONResponse.class
                    );
                
                System.debug('Products from API: ' + (apiResponse.products != null ? apiResponse.products.size() : 0));
                
                Map<String, Object> upsertResult = processAndUpsertProducts(apiResponse.products);
                
                result.put('success', true);
                result.put('productsCreated', upsertResult.get('created'));
                result.put('productsUpdated', upsertResult.get('updated'));
                result.put('productsFailed', upsertResult.get('failed'));
                result.put('pricebookEntriesCreated', upsertResult.get('pbeCreated'));
                result.put('pricebookEntriesFailed', upsertResult.get('pbeFailed'));
                result.put('total', apiResponse.total);
                result.put('message', 'Sync completed successfully');
                
            } else {
                String errorMsg = 'HTTP Error: ' + response.getStatusCode() + ' - ' + response.getBody();
                logError('API Call Failed', errorMsg, 'ProdIntegrationController.syncProductsFromAPI', Datetime.now());
                result.put('success', false);
                result.put('error', 'Failed to fetch products from external API');
            }
            
        } catch (Exception e) {
            String errorMsg = e.getMessage() + ' - ' + e.getStackTraceString();
            logError('Exception in syncProductsFromAPI', errorMsg, 'ProdIntegrationController.syncProductsFromAPI', Datetime.now());
            result.put('success', false);
            result.put('error', 'An error occurred while syncing products: ' + e.getMessage());
        }
        
        return result;
    }

    private static String buildAPIEndpoint(Map<String, Object> filters) {
        String endpoint = '';
        
        if (filters.containsKey('searchTerm') && String.isNotBlank((String) filters.get('searchTerm'))) {
            endpoint = '/search?q=' + EncodingUtil.urlEncode((String) filters.get('searchTerm'), 'UTF-8');
        } else if (filters.containsKey('category') && String.isNotBlank((String) filters.get('category'))) {
            endpoint = '/category/' + (String) filters.get('category');
        } else {
            
            endpoint = '';
        }
        
        if (endpoint.contains('?')) {
            endpoint += '&skip=' + (filters.containsKey('skip') ? filters.get('skip') : 0);
            endpoint += '&limit=' + (filters.containsKey('limit') ? filters.get('limit') : 30);
        } else {
            endpoint += '?skip=' + (filters.containsKey('skip') ? filters.get('skip') : 0);
            endpoint += '&limit=' + (filters.containsKey('limit') ? filters.get('limit') : 30);
        }
        
        System.debug('Final Endpoint: ' + endpoint);
        return endpoint;
    }

    private static HttpResponse makeAPICall(String endpoint, String method) {
        HttpRequest req = new HttpRequest();
        req.setEndpoint('callout:dummyNC' + endpoint);
        req.setMethod(method);
        req.setHeader('Content-Type', 'application/json');
        req.setHeader('Authorization', 'test');
        req.setTimeout(120000);
        
        System.debug('Making API Call to: ' + req.getEndpoint());
        
        Http http = new Http();
        HttpResponse response = http.send(req);
        
        System.debug('Response Status: ' + response.getStatusCode());
        
        return response;
    }

    private static Map<String, Object> processAndUpsertProducts(List<DummyJSONWrapper.DummyProduct> dummyProducts) {
        Map<String, Object> result = new Map<String, Object>();
        Integer created = 0, updated = 0, failed = 0, pbeCreated = 0, pbeFailed = 0;
        
        try {
            Pricebook2 standardPB = [SELECT Id FROM Pricebook2 WHERE IsStandard = TRUE LIMIT 1];
            
            List<Product2> productsToUpsert = new List<Product2>();
            Map<String, Decimal> categoryTotalPrice = new Map<String, Decimal>();
            Map<String, Integer> categoryCount = new Map<String, Integer>();

            System.debug('=== Validating Business Rules ===');
            for (DummyJSONWrapper.DummyProduct dummyProd : dummyProducts) {
                String category = dummyProd.category;
                Decimal price = dummyProd.price;
                
                if (!categoryTotalPrice.containsKey(category)) {
                    categoryTotalPrice.put(category, 0);
                    categoryCount.put(category, 0);
                }
                
                Decimal currentCategoryTotal = categoryTotalPrice.get(category);
                Integer currentCategoryCount = categoryCount.get(category);
                
                if (currentCategoryCount < 100 && (currentCategoryTotal + price) <= 10000) {
                    categoryTotalPrice.put(category, currentCategoryTotal + price);
                    categoryCount.put(category, currentCategoryCount + 1);
                    
                    Product2 product = new Product2();
                    product.Name = dummyProd.title;
                    product.ProductCode = String.valueOf(dummyProd.id);
                    product.Description = dummyProd.description;
                    product.ExternalId__c = String.valueOf(dummyProd.id);
                    product.Category__c = dummyProd.category;
                    product.Brand__c = dummyProd.brand;
                    product.Rating__c = dummyProd.rating;
                    product.Discount__c = dummyProd.discountPercentage;
                    product.IsActive = true;
                    product.Thumbnail__c = dummyProd.thumbnail;
                    
                    productsToUpsert.add(product);
                    System.debug('Product added: ' + dummyProd.title);
                } else {
                    System.debug('Product SKIPPED: ' + dummyProd.title);
                }
            }
            
            System.debug('Products to upsert: ' + productsToUpsert.size());
            
            if (!productsToUpsert.isEmpty()) {
                List<Database.UpsertResult> upsertResults = Database.upsert(productsToUpsert, Product2.ExternalId__c, false);
                
                List<PricebookEntry> pricebookEntries = new List<PricebookEntry>();
                
                for (Integer i = 0; i < upsertResults.size(); i++) {
                    Database.UpsertResult ur = upsertResults[i];
                    DummyJSONWrapper.DummyProduct prodData = dummyProducts[i];
                    
                    if (ur.isSuccess()) {
                        if (ur.isCreated()) {
                            created++;
                        } else {
                            updated++;
                        }
                        
                        PricebookEntry pbe = new PricebookEntry();
                        pbe.Pricebook2Id = standardPB.Id;
                        pbe.Product2Id = ur.getId();
                        pbe.UnitPrice = prodData.price;
                        pbe.IsActive = true;
                        pricebookEntries.add(pbe);
                    } else {
                        failed++;
                        String errors = '';
                        for (Database.Error error : ur.getErrors()) {
                            errors += error.getMessage() + '; ';
                        }
                        logError('Product Upsert Error', 'Product: ' + prodData.title + ' - ' + errors, 'ProdIntegrationController', Datetime.now());
                    }
                }
                
                if (!pricebookEntries.isEmpty()) {
                    List<Database.UpsertResult> pbeResults = Database.upsert(pricebookEntries, false);
                    for (Database.UpsertResult pbeResult : pbeResults) {
                        if (pbeResult.isSuccess()) {
                            pbeCreated++;
                        } else {
                            pbeFailed++;
                        }
                    }
                }
            }
            
        } catch (Exception e) {
            String errorMsg = e.getMessage() + ' - ' + e.getStackTraceString();
            logError('Exception in processAndUpsertProducts', errorMsg, 'ProdIntegrationController', Datetime.now());
        }
        
        result.put('created', created);
        result.put('updated', updated);
        result.put('failed', failed);
        result.put('pbeCreated', pbeCreated);
        result.put('pbeFailed', pbeFailed);
        
        return result;
    }

    @AuraEnabled(cacheable=true)
    public static List<Map<String, Object>> getProducts(String category, String brand, String searchTerm) {
        List<Map<String, Object>> results = new List<Map<String, Object>>();
        
        try {
            Pricebook2 standardPB = [SELECT Id FROM Pricebook2 WHERE IsStandard = TRUE LIMIT 1];
            
            String query = 'SELECT Id, Name, ProductCode, Description, ExternalId__c, ' +
                        'Category__c, Brand__c, Thumbnail__c, Rating__c, Discount__c, ' +
                        '(SELECT Id, UnitPrice, CurrencyIsoCode FROM PricebookEntries ' +
                        'WHERE Pricebook2Id = \'' + standardPB.Id + '\' AND IsActive = TRUE) ' +
                        'FROM Product2 WHERE IsActive = TRUE';
            
            List<String> whereConditions = new List<String>();
            
            if (String.isNotBlank(category)) {
                whereConditions.add('Category__c = \'' + String.escapeSingleQuotes(category) + '\'');
            }
            if (String.isNotBlank(brand)) {
                whereConditions.add('Brand__c = \'' + String.escapeSingleQuotes(brand) + '\'');
            }
            if (String.isNotBlank(searchTerm)) {
                whereConditions.add('(Name LIKE \'%' + String.escapeSingleQuotes(searchTerm) + '%\' OR Description LIKE \'%' + String.escapeSingleQuotes(searchTerm) + '%\')');
            }
            
            if (!whereConditions.isEmpty()) {
                query += ' AND (' + String.join(whereConditions, ' OR ') + ')';
            }
            
            query += ' LIMIT 100';
            
            List<Product2> products = Database.query(query);
            
            for (Product2 prod : products) {
                Map<String, Object> prodMap = new Map<String, Object>();
                prodMap.put('id', prod.Id);
                prodMap.put('externalId', prod.ExternalId__c);
                prodMap.put('name', prod.Name);
                prodMap.put('category', prod.Category__c);
                prodMap.put('brand', prod.Brand__c);
                prodMap.put('description', prod.Description);
                prodMap.put('thumbnail', prod.Thumbnail__c);
                prodMap.put('rating', prod.Rating__c);
                prodMap.put('discount', prod.Discount__c);
                
                if (!prod.PricebookEntries.isEmpty()) {
                    PricebookEntry pbe = prod.PricebookEntries[0];
                    prodMap.put('price', pbe.UnitPrice);
                    prodMap.put('currency', pbe.CurrencyIsoCode);
                }
                
                results.add(prodMap);
            }
            
        } catch (Exception e) {
            logError('Exception in getProducts', e.getMessage(), 'ProdIntegrationController.getProducts', Datetime.now());
        }
        
        return results;
    }

    @AuraEnabled(cacheable=true)
    public static List<String> getCategories() {
        try {
            List<AggregateResult> categories = [
                SELECT Category__c 
                FROM Product2 
                WHERE Category__c != null
                GROUP BY Category__c
                ORDER BY Category__c
            ];
            
            List<String> categoryList = new List<String>();
            for (AggregateResult ar : categories) {
                categoryList.add((String) ar.get('Category__c'));
            }
            return categoryList;
            
        } catch (Exception e) {
            logError('Exception in getCategories', e.getMessage(), 'ProdIntegrationController.getCategories', Datetime.now());
            return new List<String>();
        }
    }

    @AuraEnabled(cacheable=true)
    public static List<String> getBrands() {
        try {
            List<AggregateResult> brands = [
                SELECT Brand__c 
                FROM Product2 
                WHERE Brand__c != null
                GROUP BY Brand__c
                ORDER BY Brand__c
            ];
            
            List<String> brandList = new List<String>();
            for (AggregateResult ar : brands) {
                brandList.add((String) ar.get('Brand__c'));
            }
            return brandList;
            
        } catch (Exception e) {
            logError('Exception in getBrands', e.getMessage(), 'ProdIntegrationController.getBrands', Datetime.now());
            return new List<String>();
        }
    }

    @AuraEnabled
    public static Decimal calculateTotalStockValue(List<String> productIds) {
        try {
            Pricebook2 standardPB = [SELECT Id FROM Pricebook2 WHERE IsStandard = TRUE LIMIT 1];
            
            List<AggregateResult> result = [
                SELECT SUM(UnitPrice) totalValue 
                FROM PricebookEntry 
                WHERE Pricebook2Id = :standardPB.Id 
                AND Product2Id IN :productIds
                AND IsActive = TRUE
            ];
            
            if (result.isEmpty()) {
                return 0;
            }
            
            Decimal totalValue = (Decimal) result[0].get('totalValue');
            return totalValue != null ? totalValue : 0;
            
        } catch (Exception e) {
            logError('Exception in calculateTotalStockValue', e.getMessage(), 'ProdIntegrationController', Datetime.now());
            return 0;
        }
    }

    @AuraEnabled(cacheable=true)
    public static List<Map<String, String>> getPricebooks() {
        List<Map<String, String>> pricebooks = new List<Map<String, String>>();
        
        try {
            List<Pricebook2> pbs = [
                SELECT Id, Name 
                FROM Pricebook2 
                WHERE IsActive = TRUE 
                ORDER BY Name
            ];
            
            for (Pricebook2 pb : pbs) {
                Map<String, String> pbMap = new Map<String, String>();
                pbMap.put('id', pb.Id);
                pbMap.put('name', pb.Name);
                pricebooks.add(pbMap);
            }
            
        } catch (Exception e) {
            logError('Exception in getPricebooks', e.getMessage(), 'ProdIntegrationController', Datetime.now());
        }
        
        return pricebooks;
    }

    private static void logError(String errorMessage, String stackTrace, String mdtName, Datetime now) {
        try {
            Error__c error = new Error__c();
            error.Type__c = 'API Error';
            error.Error_Details__c = stackTrace;
            error.Metadata_Name__c = mdtName;
            error.Timestamp__c = now;
            insert error;
        } catch (Exception e) {
            System.debug('Error logging error: ' + e.getMessage());
        }
    }
}