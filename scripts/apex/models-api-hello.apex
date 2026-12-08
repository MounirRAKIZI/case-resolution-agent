aiplatform.ModelsAPI.createGenerations_Request request = new aiplatform.ModelsAPI.createGenerations_Request();
request.modelName = 'sfdc_ai__DefaultOpenAIGPT4OmniMini';

aiplatform.ModelsAPI_GenerationRequest body = new aiplatform.ModelsAPI_GenerationRequest();
body.prompt = 'Classify the urgency of this support case as LOW, MEDIUM or HIGH. Answer with one word only. Case: My X200 Pro reboots every 10 minutes and our whole office is offline.';
request.body = body;

aiplatform.ModelsAPI modelsAPI = new aiplatform.ModelsAPI();
aiplatform.ModelsAPI.createGenerations_Response response = modelsAPI.createGenerations(request);
System.debug('RESULT: ' + response.Code200.generation.generatedText);
