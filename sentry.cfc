/**
* Sentry SDK for ColdFusion
*
* This CFC is based on the original raven-cfml client developed
* by jmacul2 (https://github.com/jmacul2/raven-cfml)
*
* The CFC has been updated to full script with support to instantiate
* and use as a singleton. Also some functions have been rewritten to
* use either new ColdFusion language enhancements or existing ACF functions.
*
* This CFC is for use with ColdFusion 2016 testing on earlier
* versions of ColdFusion has not been done.
*
* Sentry SDK Documentation
* https://develop.sentry.dev/sdk/
*
*/
component displayname="Sentry" output="false" accessors="true"{

	property name="environment" type="string";
	property name="levels" type="array";
	property name="logger" type="string" default="sentry-cfml";
	property name="platform" type="string" default="cfml";
	property name="release" type="string";
	property name="privateKey" type="string" hint="Private Key for your Sentry Account";
	property name="projectID" type="numeric" hint="Project ID for your Sentry Account";
	property name="publicKey" type="string" hint="Public Key for your Sentry Account";
	property name="version" type="string" default="1.1.1" hint="sentry-cfml version";
	property name="sentryUrl" type="string" default="https://sentry.io";
	property name="sentryVersion" type="string" default="7";
	property name="serverName" type="string";

	/**
	* @release The release version of the application.
	* @environment The environment name, such as ‘production’ or ‘staging’.
	* @DSN A DSN string to connect to Sentry's API, the values can also be passed as individual arguments
	* @publicKey The Public Key for your Sentry Account
	* @privateKey The Private Key for your Sentry Account
	* @projectID The ID Sentry Project
	* @sentryUrl The Sentry API url which defaults to https://sentry.io
	* @serverName The name of the server, defaults to cgi.server_name
	*/
	public Sentry function init(
		required string release,
		required string environment,
		string DSN = "",
		string publicKey = "",
		string privateKey = "",
		numeric projectID = 0,
		string sentryUrl = "",
		string serverName = cgi.server_name
	) {
		// set optional key
		setPrivateKey(arguments.privateKey);
		// set keys via DSN or arguments
		if ( len(trim(arguments.DSN))){
			parseDSN(arguments.DSN);
		}
		else if (
			( len(trim(arguments.publicKey)) ) &&
			( arguments.projectID > 0 )
		) {
			setPublicKey(arguments.publicKey);
			setProjectID(arguments.projectID);
		}
		else {
			throw(message = "You must pass in a valid DSN or Project Keys and ID to instantiate the Sentry CFML Client.");
		}
		// set defaults
		setLevels(["fatal","error","warning","info","debug"]);
		// set required
		setEnvironment(arguments.environment);
		setRelease(arguments.release);
		// set optional
		setServerName(arguments.serverName);
		// overwrite defaults
		if ( len(trim(arguments.sentryUrl)) )
			setSentryUrl(arguments.sentryUrl);

		return this;
	}

	/**
	 * Parses a valid Sentry DSN with and without the secret key.
	 * {PROTOCOL}://{PUBLIC_KEY}:{SECRET_KEY}@{HOST}{PATH}/{PROJECT_ID}
	 * https://develop.sentry.dev/sdk/overview/#parsing-the-dsn
	 */
	private void function parseDSN( required string DSN ){
		var pattern  = "^(?:(\w+):)?\/\/(\w+):?(\w+)?@([\w\.\-:]+)\/(.*)";
		var result   = reFind( pattern, arguments.DSN, 1, true );
		var segments = [];

		for ( var i = 2; i LTE arrayLen( result.pos ); i++ ) {
			// If the secret key is ommitted, the capture group will have a pos and len of 0
			if ( result.len[ i ] ) {
				segments.append(
					mid(
						arguments.DSN,
						result.pos[ i ],
						result.len[ i ]
					)
				);
			}
		}

		if ( segments.len() == 4 ) {
			setSentryUrl( segments[ 1 ] & "://" & segments[ 3 ] );
			setPublicKey( segments[ 2 ] );
			setProjectID( segments[ 4 ] );
		} else if ( segments.len() == 5 ) {
			// Legacy DSN has a protocol, public key, private key, host and project ID
			setSentryUrl( segments[ 1 ] & "://" & segments[ 4 ] );
			setPublicKey( segments[ 2 ] );
			setPrivateKey( segments[ 3 ] );
			setProjectID( segments[ 5 ] );
		} else {
			throw( message = "Error parsing Sentry DSN" );
		}
	}

	/**
	 * Validates that a correct level was set for a capture
	 * The allowed levels are:
	 * 	"fatal","error","warning","info","debug"
	 * if you pass "warn", we'll switch it to "warning"
	 */
	private string function validateLevel( required string level ){
		if ( arguments.level == "warn" ) {
			arguments.level = "warning";
		}

		if ( !getLevels().findNoCase( arguments.level ) ) {
			throw(
				message = "Error Type [#arguments.level#] is invalid. Must be one of the following : " & getLevels().toString()
			);
		}
		return lCase( arguments.level );
	}

	/**
	* Capture a message
	* https://docs.sentry.io/clientdev/interfaces/message/
	*
	* @message the raw message string ( max length of 1000 characters )
	* @level The level to log
	* @path The path to the script currently executing
	* @params an optional list of formatting parameters
	* @cgiVars Parameters to send to Sentry, defaults to the CGI Scope
	* @useThread Option to send post to Sentry in its own thread
	* @userInfo Optional Struct that gets passed to the Sentry User Interface
	*/
	public void function captureMessage(
		required string message,
		string level = "info",
		string path = "",
		array params = [],
		any cgiVars = cgi,
		boolean useThread = false,
		struct userInfo = {}
	) {
		var sentryMessage = {};

		validateLevel(arguments.level);

		if (len(trim(arguments.message)) > 1000)
			arguments.message = left(arguments.message,997) & "...";

		sentryMessage = {
			"message" : arguments.message,
			"level" : arguments.level,
			"sentry.interfaces.Message" : {
				"message" : arguments.message
			}
		};

		if( arrayLen(arguments.params) > 0)
			sentryMessage["sentry.interfaces.Message"]["params"] = arguments.params;

		capture(
			captureStruct 	: sentryMessage,
			path 			: arguments.path,
			cgiVars 		: arguments.cgiVars,
			useThread 		: arguments.useThread,
			userInfo 		: arguments.userInfo
		);
	}

	/**
	* @exception The exception
	* @level The level to log
	* @path The path to the script currently executing
	* @useThread Option to send post to Sentry in its own thread
	* @userInfo Optional Struct that gets passed to the Sentry User Interface
	* @showJavaStackTrace Passes Java Stack Trace as a string to the extra attribute
	* @oneLineStackTrace Set to true to render only 1 tag context. This is not the Java Stack Trace this is simply for the code output in Sentry
	* @removeTabsOnJavaStackTrace Removes the tab on the child lines in the Stack Trace
	* @additionalData Additional metadata to store with the event - passed into the extra attribute
	* @cgiVars Parameters to send to Sentry, defaults to the CGI Scope
	* @useThread Option to send post to Sentry in its own thread
	* @userInfo Optional Struct that gets passed to the Sentry User Interface	*
	*/
	public void function captureException(
		required any exception,
		string level = "error",
		string path = "",
		boolean oneLineStackTrace = false,
		boolean showJavaStackTrace = true,
		boolean removeTabsOnJavaStackTrace = false,
		struct additionalData = {},
		any cgiVars = cgi,
		boolean useThread = false,
		struct userInfo = {},
		struct tags = {}
	) {
		var sentryException 		= {};
		var sentryExceptionExtra 	= {};
		var file 					= "";
		var fileArray 				= "";
		var currentTemplate 		= "";
		var tagContext 				= arguments.exception.TagContext;
		var i 						= 1;
		var st 						= "";
		validateLevel(arguments.level);

		/*
		* CORE AND OPTIONAL ATTRIBUTES
		* https://develop.sentry.dev/sdk/data-model/event-payloads/
		* https://develop.sentry.dev/sdk/data-model/event-payloads/exception/#attributes
		* https://develop.sentry.dev/sdk/data-model/event-payloads/message/
		*/
		sentryException = {
			"message" 	: Trim(arguments.exception.message & " " & arguments.exception.detail),
			"level" 	: arguments.level,
			"transaction" 	: Left(cgi.SCRIPT_NAME, 200),
			"exception" : {
				"value" : Trim(arguments.exception.message & " " & arguments.exception.detail),
				"type" 	: arguments.exception.type & " Error",
				"stacktrace": {	}
			}
		};

		if (arguments.showJavaStackTrace){
			st = reReplace(arguments.exception.StackTrace, "\r", "", "All");
			if (arguments.removeTabsOnJavaStackTrace)
				st = reReplace(st, "\t", "", "All");
			sentryExceptionExtra["Java StackTrace"] = listToArray(st,chr(10));
		}

		if ( StructCount(arguments.additionalData) > 0 ) {
			sentryExceptionExtra.append(arguments.additionalData);
		}

		if (structCount(sentryExceptionExtra))
			sentryException["extra"] = sentryExceptionExtra;
		if (structCount(arguments.tags))
			sentryException["tags"] = arguments.tags;


		/*
		* STACKTRACE INTERFACE
		* https://develop.sentry.dev/sdk/data-model/event-payloads/stacktrace/
		*/
		if (arguments.oneLineStackTrace)
			tagContext = [tagContext[1]];

		sentryException["exception"]["stacktrace"]["frames"] = tagContext.reverse().map( function( k, v ) {
			var ret = {
				"abs_path" 	= k["TEMPLATE"],
				"filename" 	= Replace(k["TEMPLATE"], ExpandPath("/") ,"/"),
				"lineno" 	= k["LINE"]
			};

		// The name of the function being called
			if ( k["ID"] != "??" ) {
				ret["function"] = k["ID"];
			} 
			if ( k["COLUMN"] > 0 ) {
				ret["colno"] = k["COLUMN"];
			}
		// skip source code reading if codePrintPlain is present
			if (structKeyExists(k, "codePrintPlain")) {
				ret["context_line"] = k["codePrintPlain"];
			} else {
				if (compareNoCase(k["TEMPLATE"],currentTemplate)) {
					fileArray = [];
					if (fileExists(k["TEMPLATE"])) {
						file = fileOpen(k["TEMPLATE"], "read");
						while (!fileIsEOF(file))
							arrayAppend(fileArray, fileReadLine(file));
						fileClose(file);
					}
					currentTemplate = k["TEMPLATE"];
				}
				if (arrayLen(fileArray)) {
					// for source code rendering
					ret["pre_context"] = [];
					for ( var a = 5; a >= 1; a-- ) {
						if ( k["LINE"] - a >= 1 ) {
							ret["pre_context"].append(fileArray[k["LINE"]-a]);
						}
					}
					ret["context_line"] = fileArray[k["LINE"]];

					ret["post_context"] = [];
					for ( var a = 1; a <= 5; a++ ) {
						if (arrayLen(fileArray) >= k["LINE"]+a) {
							ret["post_context"].append(fileArray[k["LINE"]+a]);
						}
					}
				}
			}
			return ret;
		});
		
		capture(
			captureStruct 	: sentryException,
			path 			: arguments.path,
			cgiVars 		: arguments.cgiVars,
			useThread 		: arguments.useThread,
			userInfo 		: arguments.userInfo
		);
	}

	/**
	* Prepare message to post to Sentry
	*
	* @captureStruct The struct we are passing to Sentry
	* @cgiVars Parameters to send to Sentry, defaults to the CGI Scope
	* @path The path to the script currently executing
	* @useThread Option to send post to Sentry in its own thread
	* @userInfo Optional Struct that gets passed to the Sentry User Interface
	*/
	public void function capture(
		required any captureStruct,
		any cgiVars = cgi,
		string path = "",
		boolean useThread = false,
		struct userInfo = {}
	) {
		var jsonCapture 	= "";
		var signature 		= "";
		var header 			= "";
		var timeVars 		= getTimeVars();
		var httpRequestData = getHTTPRequestData();
		var sentry_secret 	= "";

		// Add global metadata
		arguments.captureStruct["event_id"] 	= lcase(replace(createUUID(), "-", "", "all"));
		arguments.captureStruct["timestamp"] 	= timeVars.timeStamp;
		arguments.captureStruct["logger"] 		= getLogger();
		arguments.captureStruct["project"] 		= getProjectID();
		arguments.captureStruct["server_name"] 	= getServerName();
		arguments.captureStruct["platform"] 	= getPlatform();
		arguments.captureStruct["release"] 		= getRelease();
		arguments.captureStruct["environment"] 	= getEnvironment();

		/*
		* User interface
		* https://develop.sentry.dev/sdk/data-model/event-payloads/user/
		*
		* {
		*     "id" : "unique_id"
		*     "email" : "my_user"
		*     "ip_address" : "foo@example.com"
		*     "username" : ""127.0.0.1"
		* }
		*
		* All other keys are stored as extra information but not specifically processed by sentry.
		*/
		if (!structIsEmpty(arguments.userInfo))
			arguments.captureStruct["sentry.interfaces.User"] = arguments.userInfo;

		// Prepare path for HTTP Interface
		arguments.path = trim(arguments.path);
		if (!len(arguments.path))
			arguments.path = "http" & (arguments.cgiVars.server_port_secure ? "s" : "") & "://" & arguments.cgiVars.server_name & arguments.cgiVars.script_name;

		// Request interface
		// https://develop.sentry.dev/sdk/data-model/event-payloads/request/
		arguments.captureStruct["sentry.interfaces.Http"] = {
			"sessions" 		: isDefined('session') ? session : {},
			"url" 			: arguments.path,
			"method" 		: arguments.cgiVars.request_method,
			"query_string" 	: arguments.cgiVars.query_string,
			"cookies" 		: cookie,
			"env" 			: arguments.cgiVars.filter(function (k,v) {
				return v != "" && k != "http_cookie"
			}),
			"headers" 		: httpRequestData.headers
		};
		if ( StructCount(form) >0 ) {
			arguments.captureStruct["sentry.interfaces.Http"]["data"] = form;
		}
		// encode data
		jsonCapture = jsonEncode(arguments.captureStruct);
		// prepare header
		if (len(trim(getPrivateKey()))) {
			// If we have a private key, we need to sign the message
			sentry_secret = ", sentry_secret=" & getPrivateKey();
		}	
		header = "Sentry sentry_version=#getSentryVersion()#, sentry_timestamp=#timeVars.time#, sentry_key=#getPublicKey()#, sentry_client=#getLogger()#/#getVersion()#" & sentry_secret;
		// post message
		if (arguments.useThread){
			cfthread(
				action 			= "run",
				name 			= "sentry-thread-" & createUUID(),
				header   		= header,
				jsonCapture 	= jsonCapture
			){
				post(header,jsonCapture);
			}
		} else {
			post(header,jsonCapture);
		}
	}

	/**
	* Post message to Sentry
	*/
	private void function post(
		required string header,
		required string json
	) {
		var http = {};
		try {
			// send to sentry via REST API Call
			cfhttp(
				url 	: getSentryUrl() & "/api/store/",
				method 	: "post",
				timeout : "2",
				result 	: "http"
			){
				cfhttpparam(type="header",name="X-Sentry-Auth",value=arguments.header);
				cfhttpparam(type="body",value=arguments.json);
			}

			// TODO : Honor Sentry’s HTTP 429 Retry-After header any other errors
			if (!find("200",http.statuscode)){
			}
		} catch (any e) {
			// If we can't post to Sentry, we don't want to throw an error
		}
	}

	/**
	* Custom Serializer that converts data from CF to JSON format
	* in a better way
	*/
	private string function jsonEncode(
		required any data,
		string queryFormat = "query",
		string queryKeyCase = "lower",
		boolean stringNumbers = false,
		boolean formatDates = false,
		string columnListFormat = "string"
	) {
		var jsonString 		= "";
		var tempVal 		= "";
		var arKeys 			= "";
		var colPos 			= 1;
		var i 				= 1;
		var column 			= "";
		var row 			= {};
		var datakey 		= "";
		var recordcountkey 	= "";
		var columnlist 		= "";
		var columnlistkey 	= "";
		var dJSONString 	= "";
		var escapeToVals 	= "\\,\"",\/,\b,\t,\n,\f,\r";
		var escapeVals 		= "\,"",/,#Chr(8)#,#Chr(9)#,#Chr(10)#,#Chr(12)#,#Chr(13)#";
		var _data 			= arguments.data;
		var rtn 			= "";

		// BOOLEAN
		if (isBoolean(_data) && !isNumeric(_data) && !listFindNoCase("Yes,No", _data)){
			rtn = lCase(toString(_data));
		}
		// NUMBER
		else if (!stringNumbers && isNumeric(_data) && !reFind("^0+[^\.]",_data)){
			rtn = toString(_data);
		}
		// DATE
		else if (isDate(_data) && arguments.formatDates){
			rtn = '"' & dateTimeFormat(_data, "medium") & '"';
		}
		// STRING
		else if (isSimpleValue(_data)){
			rtn = '"' & replaceList(_data, escapeVals, escapeToVals) & '"';
		}
		// ARRAY
		else if (isArray(_data)){
			dJSONString = createObject("java","java.lang.StringBuffer").init("");
			for (i = 1; i <= arrayLen(_data); i++){
				if (arrayIsDefined(_data,i))
					tempVal = jsonEncode( _data[i], arguments.queryFormat, arguments.queryKeyCase, arguments.stringNumbers, arguments.formatDates, arguments.columnListFormat );
				else
					tempVal = jsonEncode( "null", arguments.queryFormat, arguments.queryKeyCase, arguments.stringNumbers, arguments.formatDates, arguments.columnListFormat );

				if (len(dJSONString.toString()))
					dJSONString.append("," & tempVal);
				else
					dJSONString.append(tempVal);
			}
			rtn = "[" & dJSONString.toString() & "]";
		}
		// STRUCT
		else if (isStruct(_data)){
			dJSONString = createObject("java","java.lang.StringBuffer").init("");
			arKeys 		= structKeyArray(_data);
			for (i = 1; i <= arrayLen(arKeys); i++){
				tempVal = jsonEncode( _data[ arKeys[i] ], arguments.queryFormat, arguments.queryKeyCase, arKeys[i] == "cookies" || arguments.stringNumbers, arguments.formatDates, arguments.columnListFormat );

				if (len(dJSONString.toString()))
					dJSONString.append(',"' & arKeys[i] & '":' & tempVal);
				else
					dJSONString.append('"' & arKeys[i] & '":' & tempVal);
			}
			rtn = "{" & dJSONString.toString() & "}";
		}
		//  QUERY
		else if (isQuery(_data)){
			dJSONString = createObject("java","java.lang.StringBuffer").init("");

			// Add query meta data
			if (!compareNoCase(arguments.queryKeyCase,"lower")){
				recordcountKey 	= "recordcount";
				columnlistKey 	= "columnlist";
				columnlist 		= lCase(_data.columnlist);
				dataKey 		= "data";
			} else {
				recordcountKey 	= "RECORDCOUNT";
				columnlistKey 	= "COLUMNLIST";
				columnlist 		= _data.columnlist;
				dataKey 		= "DATA";
			}

			dJSONString.append('"#recordcountKey#":' & _data.recordcount);

			if (!compareNoCase(arguments.columnListFormat,"array")){
				columnlist = "[" & ListQualify(columnlist, '"') & "]";
				dJSONString.append(',"#columnlistKey#":' & columnlist);
			} else {
				dJSONString.append(',"#columnlistKey#":"' & columnlist & '"');
			}

			dJSONString.append(',"#dataKey#":');

			// Make query a structure of arrays
			if (!compareNoCase(arguments.queryFormat,"query")){
				dJSONString.append("{");
				colPos = 1;

				for (column in _data.columnlist){
					if (colPos > 1)
						dJSONString.append(",");
					if (!compareNoCase(arguments.queryKeyCase,"lower"))
						column = lCase(column);

					dJSONString.append('"' & column & '":[');
					i = 1;
					for (row in _data){
						if (i > 1)
							dJSONString.append(",");
						tempVal = jsonEncode( row[column], arguments.queryFormat, arguments.queryKeyCase, arguments.stringNumbers, arguments.formatDates, arguments.columnListFormat );
						dJSONString.append(tempVal);
						i++;
					}
					dJSONString.append("]");
					colPos++;
				}

				dJSONString.append("}");
			}
			// Make query an array of structures
			else {
				dJSONString.append("[");
				i = 1;

				for (row in _data){
					if (i > 1)
						dJSONString.append(",");
					dJSONString.append("{");
					colPos = 1;

					for (column in _data.columnlist){
						if (colPos > 1)
							dJSONString.append(",");
						if (!compareNoCase(arguments.queryKeyCase,"lower"))
							column = lCase(column);
						tempVal = jsonEncode( row[column], arguments.queryFormat, arguments.queryKeyCase, arguments.stringNumbers, arguments.formatDates, arguments.columnListFormat );
						dJSONString.append('"' & column & '":' & tempVal);
						colPos++;
					}
					dJSONString.append("}");
				}
				dJSONString.append("]");
			}
			// Wrap all query data into an object
			rtn = "{" & dJSONString.toString() & "}";
		}
		// FUNCTION
		else if (listFindNoCase(StructKeyList(getFunctionList()), _data) || isCustomFunction(_data)){
			rtn = '"' & "function()" & '"';
		}
		// UNKNOWN OBJECT TYPE
		else {
			rtn = '"' & "unknown-obj" & '"';
		}

		return rtn;
	}

	/**
	* Get UTC time values
	*/
	private struct function getTimeVars() {
		var time 		= now();
		var timeVars 	= {
			"time" 			: time.getTime(),
			"utcNowTime" 	: dateConvert("Local2UTC", time)
		};
		timeVars.timeStamp = dateformat(timeVars.utcNowTime, "yyyy-mm-dd") & "T" & timeFormat(timeVars.utcNowTime, "HH:mm:ss");
		return timeVars;
	}
}