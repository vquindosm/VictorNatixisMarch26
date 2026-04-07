/**
 * @description       : 
 * @author            : VQM - Cloud Coachers
 * @group             : 
 * @last modified on  : 03-30-2026
 * @last modified by  : VQM - Cloud Coachers
**/
@isTest
global class DummyJSONWrapperTST implements HttpCalloutMock {
    
    private Integer statusCode;
    private String responseBody;
    
    global DummyJSONWrapperTST(Integer statusCode, String responseBody) {
        this.statusCode = statusCode;
        this.responseBody = responseBody;
    }
    
    global DummyJSONWrapperTST() {
        this.statusCode = 200;
        this.responseBody = getSuccessJson();
    }
    
    global HTTPResponse respond(HTTPRequest req) {
        HttpResponse res = new HttpResponse();
        res.setHeader('Content-Type', 'application/json');
        res.setStatusCode(this.statusCode);
        res.setBody(this.responseBody);
        return res;
    }
    
    private static String getSuccessJson() {
        return '{' +
            '"products":[' +
                '{' +
                    '"id":1,' +
                    '"title":"Red Lipstick",' +
                    '"description":"A beautiful red lipstick",' +
                    '"category":"beauty",' +
                    '"brand":"TestBrand",' +
                    '"price":29.99,' +
                    '"stock":50,' +
                    '"rating":4.5,' +
                    '"discountPercentage":5.0,' +
                    '"images":["https://cdn.dummyjson.com/product-images/beauty/red-lipstick/thumbnail.webp"],' +
                    '"sku":"SKU-BEAUTY-001"' +
                '},' +
                '{' +
                    '"id":2,' +
                    '"title":"Blue Lipstick",' +
                    '"description":"A beautiful blue lipstick",' +
                    '"category":"beauty",' +
                    '"brand":"TestBrand",' +
                    '"price":25.99,' +
                    '"stock":40,' +
                    '"rating":4.2,' +
                    '"discountPercentage":10.0,' +
                    '"images":["https://cdn.dummyjson.com/product-images/beauty/blue-lipstick/thumbnail.webp"],' +
                    '"sku":"SKU-BEAUTY-002"' +
                '}' +
            '],' +
            '"total":2,' +
            '"skip":0,' +
            '"limit":30' +
        '}';
    }
    
    private static String getErrorJson() {
        return '{' +
            '"error": "Internal Server Error",' +
            '"message": "Something went wrong on the API"' +
        '}';
    }
}